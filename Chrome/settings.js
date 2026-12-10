const get = id => document.getElementById(id);
async function render() {
    const {config, status} = await chrome.storage.local.get(["config", "status"]);
    get("setup").hidden = !!config;
    get("connected").hidden = !config;
    get("account").textContent = config ? config.username + " → " + config.repo : "";
    get("status").textContent = [status?.message, status?.synced ? "Last checked " + new Date(status.synced).toLocaleString() : ""].filter(Boolean).join(" ");
}
async function send(message) {
    const buttons = [...document.querySelectorAll("button")];
    buttons.forEach(button => button.disabled = true);
    get("status").textContent = "Checking…";
    try {
        const response = await chrome.runtime.sendMessage(message);
        await render();
        if (response?.error) get("status").textContent = response.error;
        if (response?.ok) { get("token").value = ""; get("replacement").value = ""; }
    } catch { get("status").textContent = "Could not reach the extension. Reopen settings and retry."; }
    finally { buttons.forEach(button => button.disabled = false); }
}
get("setup").onsubmit = event => {
    event.preventDefault();
    send({type:"connect", repo:get("repo").value, token:get("token").value});
};
get("renew").onsubmit = event => {
    event.preventDefault();
    send({type:"renew", token:get("replacement").value});
};
get("retry").onclick = () => send({type:"retry"});
get("disable").onclick = () => send({type:"disable"});
chrome.storage.onChanged.addListener((changes, area) => {
    if (area === "local" && (changes.config || changes.status)) render();
});
render();
