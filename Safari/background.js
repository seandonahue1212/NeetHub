// A content script cannot use Safari native messaging directly. Bind the
// request to Safari's own tab ID and verify the sender before forwarding.
browser.runtime.onMessage.addListener((message, sender) => {
    if (!sender.tab || !Number.isInteger(sender.tab.id) || sender.tab.id < 0 ||
        (sender.frameId != null && sender.frameId !== 0) ||
        !/^https:\/\/(www\.)?neetcode\.io\//.test(sender.url || sender.tab.url || "") ||
        !["check", "save"].includes(message?.action)) return;
    return browser.runtime.sendNativeMessage("leetboard", { ...message, tab: String(sender.tab.id) });
});
