// A visit or submit schedules a look at the account's actual submission verdicts.
if (window.top === window && !location.hash.startsWith("#leetboard-sync-")) {
    let lastSignal = 0;
    const schedule = () => {
        if (Date.now() - lastSignal < 2000) return;
        lastSignal = Date.now();
        chrome.runtime.sendMessage({type: "visit"}).catch(() => {});
    };
    schedule();
    document.addEventListener("click", event => {
        const button = event.target.closest?.("button");
        if (button && /submit/i.test(button.getAttribute("aria-label") || button.textContent)) schedule();
    }, true);
    document.addEventListener("keydown", event => {
        if ((event.ctrlKey || event.metaKey) && event.key === "Enter") schedule();
    }, true);
}
