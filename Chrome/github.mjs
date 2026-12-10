const api = "https://api.github.com/repos/";
export function repository(input) {
    const name = input.trim().replace(/^https:\/\/github\.com\//, "").replace(/\/$/, "");
    if (!/^[A-Za-z0-9-]+\/[A-Za-z0-9._-]+$/.test(name) || /\/\.{1,2}$/.test(name)) {
        throw Error("Enter the GitHub repository as owner/name.");
    }
    return name;
}

export function acceptedRows(rows, sinceDay, now = new Date()) {
    if (!Array.isArray(rows)) throw Error("NeetCode returned an incomplete activity list.");
    const unique = new Map();
    for (const row of rows) {
        if (row?.status !== "Accepted" || !/^[a-z0-9][a-z0-9_-]{0,149}$/.test(row.problem) ||
            !/^\d{4}-\d\d-\d\dT\d\d:\d\d:00Z$/.test(row.timestamp)) throw Error("Unverified submission in activity list.");
        const instant = new Date(row.timestamp);
        if (!Number.isFinite(+instant) || instant.toISOString().replace(".000Z","Z") !== row.timestamp ||
            row.timestamp.slice(0,10) < sinceDay || instant > now) throw Error("Unexpected submission date.");
        const record = {problem: row.problem, timestamp: row.timestamp, status: "Accepted"};
        unique.set(record.timestamp + "/" + record.problem, record);
    }
    return [...unique.values()].sort((a,b) => a.timestamp.localeCompare(b.timestamp));
}

export class PrivateRepo {
    constructor(config, transport = fetch) {
        this.base = api + repository(config.repo);
        this.token = config.token;
        this.id = config.repoId;
        this.transport = transport;
    }
    request(path, options = {}) {
        return this.transport(this.base + path, {
            ...options, redirect: "error", credentials: "omit", cache: "no-store",
            headers: {Authorization: "Bearer " + this.token, Accept: "application/vnd.github+json",
                      "Content-Type": "application/json"}
        });
    }
    async check() {
        const response = await this.request("");
        if (!response.ok) throw Error("GitHub could not open the repo (" + response.status + "). Check the token and repository name.");
        const repo = await response.json();
        if (repo.private !== true || repo.visibility !== "private") throw Error("Make this repository private before enabling sync.");
        if (!Number.isSafeInteger(repo.id) || (this.id && this.id !== repo.id)) throw Error("The GitHub repository has changed.");
        return repo.id;
    }
    async publish(record) {
        await this.check();
        const key = record.timestamp.replace(/:/g, "-");
        const path = "/contents/.leetboard/accepted/" + key.slice(0,10) + "/" + record.problem + "-" + key.slice(11,16) + ".json";
        const content = btoa(JSON.stringify(record) + "\n");
        const exists = async () => {
            const res = await this.request(path);
            if (res.status === 404) return false;
            if (!res.ok) throw Error("GitHub could not read the solve record (" + res.status + ").");
            const item = await res.json();
            if (item.encoding !== "base64" || item.content?.replace(/\s/g, "") !== content) {
                throw Error("A different file already exists for this solve.");
            }
            return true;
        };
        if (await exists()) return;
        // LeetBoard 2.0 reads this accepted-only commit format and the author date.
        const response = await this.request(path, {method: "PUT", body: JSON.stringify({
            message: "Add: " + record.problem + " - submission-" + Date.parse(record.timestamp) / 1000,
            content, author: {name:"LeetBoard", email:"private-sync@leetboard.invalid", date:record.timestamp}
        })});
        if (response.status === 201) return;
        if ([409,422].includes(response.status) && await exists()) return;
        throw Error("GitHub could not save this solve (" + response.status + "). Check Contents read/write access and branch rules.");
    }
}
