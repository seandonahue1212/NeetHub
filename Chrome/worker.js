import {acceptedRows, PrivateRepo, repository} from "./github.mjs";

const site = "https://neetcode.io";
const local = chrome.storage.local;
const trusted = local.setAccessLevel({accessLevel: "TRUSTED_CONTEXTS"});
const alarm = chrome.alarms;
const day = date => new Date(date).toISOString().slice(0, 10);
let working;

async function settings() {
    await trusted;
    return (await local.get("config")).config;
}

async function readActivity(config, since) {
    const marker = "#leetboard-sync-" + crypto.randomUUID();
    const tab = await chrome.tabs.create({url: site + "/profile" + marker, active: false});
    await chrome.storage.session.set({scanTab: {id:tab.id, marker}});
    try {
        let ready = false;
        for (let n = 0; n < 100; n++) {
            const current = await chrome.tabs.get(tab.id);
            if (current.status === "complete" && current.url?.startsWith(site + "/") &&
                new URL(current.url).hash === marker) { ready = true; break; }
            await new Promise(resolve => setTimeout(resolve, 200));
        }
        if (!ready) throw Error("Could not load the NeetCode profile.");
        const target = {tabId: tab.id};
        await chrome.scripting.executeScript({target, world: "MAIN", files: ["scanner.js"]});
        const [response] = await chrome.scripting.executeScript({target, world: "MAIN",
            func: async (name, date, hash) => {
                try { return {data: await scanSignedInProfile(name, date, hash)}; }
                catch (error) { return {error: String(error.message || "NeetCode activity scan failed.")}; }
            }, args: [config.username || "", since, marker]});
        if (!response?.result?.data) throw Error(response?.result?.error || "NeetCode activity is unavailable.");
        return response.result.data;
    } finally { await closeScanTab(); }
}

async function closeScanTab() {
    const {scanTab} = await chrome.storage.session.get("scanTab");
    if (!scanTab) return;
    const tab = await chrome.tabs.get(scanTab.id).catch(() => null);
    const url = tab?.url && new URL(tab.url);
    const redirected = !tab?.active && ["/", "/login", "/profile"].includes(url?.pathname);
    if (url?.origin === site && (url.hash === scanTab.marker || redirected)) {
        await chrome.tabs.remove(tab.id).catch(() => {});
    }
    await chrome.storage.session.remove("scanTab");
}

function run(job) {
    if (working) return working;
    working = job().finally(() => { working = null; });
    return working;
}

async function sync(config, connecting = false) {
    const started = Date.now();
    const github = new PrivateRepo(config);
    config.repoId = await github.check();
    github.id = config.repoId;
    const since = config.cursor || day(started);
    const result = await readActivity(config, since);
    if (typeof result.username !== "string" || !result.username || (config.username && config.username !== result.username)) {
        throw Error("Sign in to the NeetCode account linked to this extension.");
    }
    const records = acceptedRows(result.submissions, since);
    config.username = result.username;
    // Save the start day before writing. A failed upload resumes from that day.
    config.cursor = since;
    if (connecting) await local.set({config});
    const seen = new Set(config.published || []);
    for (const row of records) {
        const key = row.timestamp + "/" + row.problem;
        if (seen.has(key)) continue;
        await github.publish(row);
        seen.add(key);
    }
    // Overlap the previous UTC day to catch delayed verdicts around midnight.
    config.cursor = [since, day(started - 86400000)].sort()[1];
    config.published = [...seen].filter(key => key.slice(0,10) >= config.cursor);
    await local.set({config, status: {synced: Date.now(), message: "Sync is on."}});
    await chrome.action.setBadgeText({text: ""});
}
async function recordingErrors(job) {
    try { await job(); return {ok:true}; }
    catch (error) {
        const message = error.message || "Could not sync. Check the extension settings.";
        const {status} = await local.get("status");
        await local.set({status: {...status, message}});
        await chrome.action.setBadgeText({text:"!"});
        return {ok:false, error:message};
    }
}
async function periodic(userActivity) {
    await run(() => recordingErrors(async () => {
        const config = await settings();
        if (!config) return;
        await closeScanTab();
        if (!userActivity) {
            const tabs = await chrome.tabs.query({url:site + "/*"});
            const {status} = await local.get("status");
            if (!tabs.length && status?.message === "Sync is on.") return;
        }
        await sync(config);
    }));
}
async function ensureTimer() {
    if (!await alarm.get("check")) await alarm.create("check", {periodInMinutes:5});
}
chrome.runtime.onInstalled.addListener(ensureTimer);
chrome.runtime.onStartup.addListener(async () => { await ensureTimer(); await periodic(true); });
chrome.alarms.onAlarm.addListener(item => periodic(item.name === "after-visit"));
chrome.action.onClicked.addListener(() => chrome.runtime.openOptionsPage());
chrome.runtime.onMessage.addListener((message, sender, reply) => {
    if (message.type === "visit" && sender.tab && sender.url?.startsWith(site + "/")) {
        settings().then(async config => {
            if (config) await alarm.create("after-visit", {delayInMinutes: 0.5});
            reply({});
        }).catch(() => reply({}));
        return true;
    }
    if (sender.url !== chrome.runtime.getURL("settings.html")) return;
    if (working) { reply({error:"A sync is running. Try again in a moment."}); return; }
    run(() => recordingErrors(async () => {
        await closeScanTab();
        const config = await settings();
        if (message.type === "connect" && !config) {
            const repo = repository(message.repo);
            if (!message.token?.trim()) throw Error("Enter a fine-grained GitHub token.");
            await sync({repo, token:message.token.trim()}, true);
            await ensureTimer();
        } else if (message.type === "renew" && config && message.token?.trim()) {
            const updated = {...config, token:message.token.trim()};
            await new PrivateRepo(updated).check();
            await local.set({config:updated});
            await sync(updated);
        } else if (message.type === "retry" && config) {
            await sync(config);
        } else if (message.type === "disable") {
            await local.remove(["config","status"]);
            await chrome.action.setBadgeText({text:""});
        } else throw Error("Reopen settings and try again.");
    })).then(reply);
    return true;
});
