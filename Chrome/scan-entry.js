// This file is packaged together with the same Daily Activity reader used on iPhone.
async function scanSignedInProfile(expected, sinceDay, marker) {
    const owner = () => {
        if (location.origin !== "https://neetcode.io" || location.hash !== marker) return null;
        const path = location.pathname.match(/^\/user\/([^/]+)\/?$/);
        if (!path || !document.querySelector("app-sign-in .profile-pic-container, app-sign-in [aria-label='Account menu']")) return null;
        return path[1];
    };
    for (let attempt = 0; attempt < 80 && !owner(); attempt++) {
        await new Promise(resolve => setTimeout(resolve, 250));
    }
    const username = owner();
    if (!username) throw Error("Sign in to NeetCode in this Chrome profile, then retry.");
    if (expected && username !== expected) throw Error("The signed-in NeetCode account has changed.");
    // /profile redirects to the signed-in handle. Verify the account menu also
    // links to this handle in case another tab switched accounts mid-scan.
    const matchesMenu = async () => {
        const signin = document.querySelector("app-sign-in");
        if (!signin) return false;
        if (!signin.querySelector("[role='menu']")) signin.querySelector("[aria-label='Account menu']")?.click();
        for (let n = 0; n < 15; n++) {
            const links = signin.querySelectorAll("[role='menu'] a[href]");
            if ([...links].some(link => link.origin === location.origin && link.pathname === "/user/" + username)) return true;
            await new Promise(resolve => setTimeout(resolve, 100));
        }
        return false;
    };
    if (!await matchesMenu()) throw Error("Could not verify the signed-in NeetCode handle.");
    const report = await LeetBoardActivity.scan(location, false, undefined, {sinceDay, pageWorld: true});
    if (owner() !== username || !await matchesMenu()) throw Error("The NeetCode account changed during sync.");
    return {username, submissions: report.submissions};
}
