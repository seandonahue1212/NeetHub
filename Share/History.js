// Read the same date menu, submission rows and status badges a signed-in user sees.
// Do not read cookies, tokens, solution code, or use private NeetCode endpoints.
const LeetBoardActivity = (() => {
    const pause = ms => new Promise(resolve => setTimeout(resolve, ms));
    const text = el => (el?.textContent || "").trim();
    const requireValue = (value, message = "layout") => {
        if (!value) throw new Error(message);
        return value;
    };
    async function until(check, timeout = 18000) {
        const end = Date.now() + timeout;
        do {
            const value = check();
            if (value) return value;
            await pause(100);
        } while (Date.now() < end);
        throw new Error("timeout");
    }
    function settings(doc) {
        const toggle = doc.querySelector(".commit-toggle-row input.toggle-input");
        const hint = text(doc.querySelector(".commit-toggle-row .commit-filter-hint"));
        const filter = text(doc.querySelector(".commit-status-filter .dropdown-trigger"));
        requireValue(toggle?.checked && !toggle.disabled && filter === "Accepted Only"
            && hint === "Only accepted submissions will be committed", "filter");
        const links = doc.querySelectorAll(".repo-display a.repo-link");
        requireValue(links.length === 1, "repository");
        const url = new URL(links[0].href);
        const repo = url.pathname.match(/^\/([a-z0-9][a-z0-9-]{0,38}\/[a-z0-9._-]{1,100})\/?$/i);
        requireValue(url.origin === "https://github.com" && repo, "repository");
        return repo[1];
    }
    function instant(day, clock) {
        const parts = clock.match(/^(1[0-2]|[1-9]|0[1-9]):([0-5]\d)\s*([AP]M)$/i);
        requireValue(parts && /^\d{4}-\d{2}-\d{2}$/.test(day));
        const hour = (+parts[1] % 12) + (parts[3].toUpperCase() === "PM" ? 12 : 0);
        const value = day + "T" + String(hour).padStart(2,"0") + ":" + parts[2] + ":00Z";
        requireValue(new Date(value).toISOString().slice(0, 10) === day);
        return value;
    }
    // Daily Activity exposes the display name, but its row action has the actual
    // problem URL. Resolve that action synchronously in the page's own JS world.
    // Only the newly created activity frame is affected. Never open problem tabs.
    function markProblemLinks(doc, win) {
        const original = win.open;
        try {
            for (const row of doc.querySelectorAll("app-activity tr.submission-row")) {
                if (row.querySelector(".status-badge.accepted")?.textContent.trim() !== "Accepted") continue;
                let href = "";
                win.open = path => { href = String(path); return null; };
                if (win.open === original) return;
                try { row.click(); } finally { win.open = original; }
                if (href) row.setAttribute("data-leetboard-link", href);
            }
        } finally { win.open = original; }
    }
    function resolveIDs(doc) {
        const script = doc.createElement("script");
        script.textContent = "(" + markProblemLinks.toString() + ")(document, window)";
        doc.documentElement.appendChild(script);
        script.remove();
    }
    function readRows(root, day, expected, origin) {
        const results = [];
        for (const row of root.querySelectorAll("tr.submission-row")) {
            if (text(row.querySelector(".status-badge.accepted")) !== "Accepted") continue;
            const link = new URL(requireValue(row.getAttribute("data-leetboard-link")), origin);
            const match = link.pathname.match(/^\/problems\/([a-z0-9][a-z0-9_-]{0,149})\/history\/?$/i);
            requireValue(link.origin === origin && match);
            results.push({ problem: match[1], timestamp: instant(day, text(row.querySelector(".time-text"))), status: "Accepted" });
        }
        requireValue(results.length === expected, "incomplete");
        return results;
    }
    async function activity(frame, origin, progress = () => {}, options = {}) {
        const doc = frame.contentDocument;
        const win = frame.contentWindow;
        const root = requireValue(doc.querySelector("app-activity"));
        const find = s => root.querySelector(s);
        const dates = () => Array.from(root.querySelectorAll(".date-selector button.dropdown-item"));
        const menu = requireValue(find(".date-selector .dropdown-menu"));
        const scroll = () => {
            menu.scrollTop = menu.scrollHeight;
            menu.dispatchEvent(new win.Event("scroll"));
        };
        find(".date-selector .dropdown-trigger").click();
        await until(() => dates().length && !find(".loading-state"));
        // The site adds 20 dates per scroll. Never assume the first page is all.
        const todayOnly = options.sinceDay === new Date().toISOString().slice(0, 10);
        while (!todayOnly) {
            const count = dates().length;
            scroll();
            await pause(350);
            await until(() => !find(".dropdown-loading"));
            if (dates().length === count) break;
        }
        const days = todayOnly ? dates().slice(0, 1) : dates();
        requireValue(days.length && text(days[0]) === "Today", "incomplete");
        const seen = new Set(), submissions = [];
        for (const [index, item] of days.entries()) {
            progress(index + 1, days.length);
            if (index) {
                await pause(240);
                item.click();
            }
            const day = await until(() => {
                if (find(".error-state")) throw new Error("incomplete");
                const path = win.location.pathname.match(/^\/activity\/(\d{4}-\d{2}-\d{2})\/?$/);
                if (!path || !item.classList.contains("is-active") || find(".loading-state")) return;
                if (!find(".empty-state") && !find(".activity-content")) return;
                const expected = new Date(path[1] + "T00:00:00Z").toLocaleDateString("en-US",
                    { weekday:"long", year:"numeric", month:"long", day:"numeric", timeZone:"UTC" });
                if (text(find(".selected-date")) === expected) return path[1];
            });
            if (options.sinceDay && day < options.sinceDay) break;
            requireValue(!seen.has(day), "incomplete");
            seen.add(day);
            if (find(".empty-state")) { requireValue(index === 0, "incomplete"); continue; }
            const number = s => {
                const value = text(find(s));
                requireValue(/^\d+$/.test(value));
                return Number(value);
            };
            const total = number(".stats-summary .stat-card .stat-value");
            const accepted = number(".stat-accepted .stat-value");
            requireValue(total > 0 && accepted <= total);
            if (accepted === 0) continue;
            const rowCount = () => root.querySelectorAll("tr.submission-row").length;
            while (rowCount() < total) {
                const previous = rowCount();
                win.scrollTo(0, doc.documentElement.scrollHeight);
                win.dispatchEvent(new win.Event("scroll"));
                await until(() => rowCount() > previous, 4000);
            }
            requireValue(rowCount() === total, "incomplete");
            if (options.pageWorld) markProblemLinks(doc, win);
            else resolveIDs(doc);
            submissions.push(...readRows(root, day, accepted, origin));
        }
        return { days: seen.size, submissions };
    }
    // NeetCode redirects /profile/github to the signed-in user's edit page.
    const settingsPage = page => /^\/(?:profile\/(?:github|edit)|user\/[^/]+\/edit)\/?$/.test(page.pathname);

    function accountState(doc, page) {
        if (!["https://neetcode.io", "https://www.neetcode.io"].includes(page.origin)) return "loading";
        const signedIn = doc.querySelector('app-sign-in .profile-pic-container, app-sign-in [aria-label="Account menu"]');
        if (!signedIn) return doc.querySelector("app-sign-in button.signin-link") ? "login" : "loading";
        if (!settingsPage(page)) return "signedIn";
        const section = doc.querySelector("app-github-integration");
        if (!section || section.querySelector(".loading-state")) return "loading";
        try { return "ready:" + settings(doc); } catch (_) {}
        if (section.querySelector(".commit-toggle-row") ||
            [...section.querySelectorAll("button")].some(el => text(el) === "Connect GitHub Account")) return "local";
        return "loading";
    }

    async function scan(page, sync = settingsPage(page), progress, options) {
        const start = new Date();
        const repo = sync ? settings(document) : "";
        const frame = document.createElement("iframe");
        frame.setAttribute("aria-hidden","true");
        frame.style.cssText = "position:fixed;top:0;left:-1500px;width:1100px;height:720px;pointer-events:none;border:0";
        frame.src = page.origin + "/activity/" + start.toISOString().slice(0,10);
        document.body.appendChild(frame);
        try {
            await until(() => frame.contentDocument?.querySelector("app-activity .date-selector button.dropdown-item"));
            const report = await activity(frame, page.origin, progress, options);
            if (sync) requireValue(settings(document) === repo, "filter");
            return { kind:"activity", repo, start:start.toISOString(), ...report };
        } finally { frame.remove(); }
    }
    return { scan, settings, settingsPage, accountState, instant, readRows, activity };
})();

// Run only on an explicit Share from the signed-in LeetCode submissions page.
// The browser supplies its own same-origin session. Never read cookies or request code.
async function leetCodeHistory(page) {
    const query = `query history($offset:Int!,$key:String) {
        userStatus { isSignedIn username }
        submissionList(offset:$offset,limit:20,lastKey:$key) {
            lastKey hasNext submissions { id titleSlug statusDisplay timestamp }
        }
    }`;
    const ids = new Set(), accepted = [];
    let username, key = null;
    while (ids.size < 100000) {
        const url = new URL("/graphql/", page.origin);
        url.searchParams.set("query", query);
        url.searchParams.set("variables", JSON.stringify({offset:ids.size, key}));
        const response = await fetch(url.href, {credentials:"same-origin", cache:"no-store", redirect:"error"});
        if (!response.ok) throw Error("load");
        const {data, errors} = await response.json();
        const user = data?.userStatus;
        const list = data?.submissionList;
        if (errors?.length || !user?.isSignedIn || !user.username ||
            (username && user.username !== username) || !Array.isArray(list?.submissions) ||
            typeof list.hasNext !== "boolean") throw Error("incomplete");
        username = user.username;
        for (const item of list.submissions) {
            if (!item.id || ids.has(item.id)) throw Error("incomplete");
            ids.add(item.id);
            if (item.statusDisplay !== "Accepted") continue;
            accepted.push({titleSlug:item.titleSlug, timestamp:String(item.timestamp), status:"Accepted"});
        }
        if (!list.hasNext) return {kind:"leetcode", complete:true, username, submissions:accepted};
        if (!list.submissions.length) throw Error("incomplete");
        key = list.lastKey || null;
        await new Promise(resolve => setTimeout(resolve, 350));
    }
    throw Error("incomplete");
}

// Safari runs this only when the user chooses LeetBoard in the share sheet.
// Return a problem ID and visible dates only. Never read editor text or session data.
var ExtensionPreprocessingJS = {
    run: function (args) {
        const finish = (slug = "", dates = []) => args.completionFunction({slug, dates});
        try {
            const page = new URL(document.location.href);
            if (page.origin === "https://leetcode.com" && /^\/submissions\/?$/.test(page.pathname)) {
                return leetCodeHistory(page).then(result => args.completionFunction(result),
                    () => args.completionFunction({kind:"leetcode-error"}));
            }
            const path = page.pathname.match(/^\/problems\/([a-zA-Z0-9_-]+)\/history\/?$/);
            if (!["https://neetcode.io", "https://www.neetcode.io"].includes(page.origin)) return finish();
            if (LeetBoardActivity.settingsPage(page) || /^\/activity\/\d{4}-\d{2}-\d{2}\/?$/.test(page.pathname)) {
                return LeetBoardActivity.scan(page).then(result => args.completionFunction(result),
                    error => args.completionFunction({ kind: "error", reason: error.message || "incomplete" }));
            }
            if (!path) return finish();
            const dates = new Set();
            const visible = el => el.getClientRects().length > 0 && getComputedStyle(el).visibility !== "hidden";
            const text = el => (el.innerText || "").trim();
            const accepted = el => visible(el) && /^Accepted$/i.test(text(el));
            const date = /\b(\d{1,2}\/\d{1,2}\/\d{4}(?:[ \t]+\d{1,2}:\d{2}(?::\d{2})?)?)(?![ \t]*[ap]m)\b/i;
            // Support a dated history table when the page provides one.
            for (const row of document.querySelectorAll('tr,[role="row"]')) {
                if (!visible(row)) continue;
                const cells = [...row.querySelectorAll('td,[role="cell"]')];
                if (!cells.some(accepted)) continue;
                const values = cells.filter(visible).map(text).filter(t => t.match(date)?.[0] === t);
                if (values.length === 1) dates.add(values[0]);
            }
            // A single submission detail has an Accepted heading and Submitted at field.
            for (const title of document.querySelectorAll('h1,h2,h3,h4,h5,h6,[role="heading"]')) {
                if (!accepted(title)) continue;
                let parent = title.parentElement;
                for (let depth = 0; parent && depth < 5; depth++, parent = parent.parentElement) {
                    if (parent === document.body || parent.querySelector('textarea,[contenteditable="true"],.monaco-editor')) break;
                    const labels = text(parent).split(/Submitted at\s*:\s*/i);
                    if (labels.length > 2) break;
                    if (labels.length === 2) {
                        const value = labels[1].match(date);
                        if (value && value.index === 0 && !/^\s*(?:[ap]m|:)/i.test(labels[1].slice(value[0].length))) dates.add(value[0]);
                        break;
                    }
                }
            }
            finish(path[1], [...dates].slice(0, 1000));
        } catch (_) { finish(); }
    }
};
