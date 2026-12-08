(async () => {
    if (window !== window.top) return;
    const page = new URL(location.href);
    const marker = page.hash.match(/^#leetboard-import=([0-9a-f-]{36})$/i)?.[1];
    if (!marker && page.pathname !== "/" && !LeetBoardActivity.settingsPage(page)) return;
    const send = message => browser.runtime.sendMessage(message);
    const wait = ms => new Promise(resolve => setTimeout(resolve, ms));
    let banner;
    function show(message) {
        if (!banner) {
            const host = document.createElement("div");
            host.style.cssText = "position:fixed;bottom:calc(14px + env(safe-area-inset-bottom));left:12px;right:12px;z-index:2147483647;pointer-events:none";
            banner = document.createElement("div");
            banner.setAttribute("role", "status");
            banner.style.cssText = "box-sizing:border-box;max-width:460px;margin:auto;padding:14px 18px;background:#0a332e;color:white;border-radius:18px;box-shadow:0 4px 24px #0003;font:500 16px/1.4 system-ui;text-align:left";
            host.attachShadow({mode:"closed"}).appendChild(banner);
            document.documentElement.appendChild(host);
        }
        banner.textContent = "LeetBoard · " + message;
    }
    let active = false;
    try {
        const session = await send({action:"check", ...(marker ? {marker} : {})});
        if (!session?.active) {
            if (marker) show("This import has expired. Start again in LeetBoard.");
            return;
        }
        active = true;
        show("Checking your NeetCode sign-in…");
        let opened = false, previous = "", since = Date.now();
        const started = since;
        while (Date.now() - started < 30 * 60 * 1000) {
            await wait(500);
            const state = LeetBoardActivity.accountState(document, new URL(location.href));
            if (state === "login") {
                since = Date.now();
                show("Sign in with Google. Your accepted solves will import automatically.");
                if (!opened && !document.querySelector("app-sign-in .signin-dropdown")) {
                    const button = [...document.querySelectorAll("app-sign-in button.signin-link")]
                        .find(el => el.getClientRects().length);
                    if (button) { button.click(); opened = true; }
                }
            } else if (state === "signedIn" && previous === state) {
                location.replace("/profile/github#github-integration");
                return;
            } else if (state === "local" && session.requiresRepo) {
                since = Date.now();
                show("Check the connected GitHub account. Auto-commit and Accepted Only must be enabled to match your calendar.");
            } else if ((state === "local" || state.startsWith("ready:")) && previous === state) {
                show("Reading your activity dates. Keep this tab open.");
                const sync = !session.local && state.startsWith("ready:");
                const report = await LeetBoardActivity.scan(new URL(location.href), sync,
                    (i,n) => show("Checking date " + i + " of " + n + ". Keep this tab open."));
                show("Saving your calendar…");
                const result = await send({action:"save", request:session.request, report});
                if (result?.error) { show(result.error); return; }
                if (!Number.isInteger(result?.saved)) throw new Error("expired");
                show(result.saved + (result.saved === 1 ? " accepted solve" : " accepted solves") +
                    " saved. " + (report.days === 1 ? "Only today was listed. " : "") +
                    (result.sync ? "GitHub sync is on. " : "Saved on this iPhone. ") + "Return to LeetBoard.");
                return;
            } else if (Date.now() - since > 60000) { throw new Error("timeout"); }
            previous = state;
        }
        show("This import has expired. Start again in LeetBoard.");
    } catch {
        if (marker || active) show("Couldn’t finish the import. Check your connection and start again in LeetBoard.");
    }
})();
