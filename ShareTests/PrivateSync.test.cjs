const test = require("node:test");
const assert = require("node:assert/strict");
const client = import("../Chrome/github.mjs");
const day = "2026-02-14";
const row = {status:"Accepted", timestamp:day + "T12:30:00Z", problem:"two-sum"};

test("private sync keeps original solve times and rejects uncertain verdicts", async () => {
    const {acceptedRows} = await client;
    assert.deepEqual(acceptedRows([row,row],day,new Date(day + "T20:00:00Z")), [row]);
    for (const invalid of [{status:"Wrong Answer"},{problem:"../../other"},{timestamp:"2026-02-31T12:30:00Z"}]) {
        assert.throws(() => acceptedRows([{...row,...invalid}], day));
    }
    assert.throws(() => acceptedRows([row],"2026-02-15"));
});
test("no commit if the repository is public or its identity changed", async () => {
    const {PrivateRepo} = await client;
    for (const repo of [{id:7,private:false,visibility:"public"},{id:8,private:true,visibility:"private"}]) {
        const requests = [];
        const git = new PrivateRepo({repo:"owner/private",repoId:7,token:"fixture"}, async (url,opt) => {
            requests.push([url,opt.method]);
            return Response.json(repo);
        });
        await assert.rejects(git.publish(row));
        assert.deepEqual(requests,[["https://api.github.com/repos/owner/private",undefined]]);
    }
});
test("retried or concurrent writes preserve an existing record", async () => {
    const {PrivateRepo} = await client;
    let exists = false, collided = false;
    const body = Buffer.from(JSON.stringify(row)+"\n").toString("base64");
    const git = new PrivateRepo({repo:"test/private",repoId:42,token:"fixture"}, async (url,opt) => {
        if (!url.includes("/contents/")) return Response.json({id:42,private:true,visibility:"private"});
        assert.ok(url.endsWith("/.leetboard/accepted/2026-02-14/two-sum-12-30.json"));
        if (opt.method === "PUT") {
            assert.equal(exists,false);
            const data = JSON.parse(opt.body);
            assert.equal(data.author.date,row.timestamp);
            assert.equal(data.content,body);
            assert.match(data.message,/^Add: two-sum - submission-\d+$/);
            collided = exists = true;
            return Response.json({}, {status:422});
        }
        return exists ? Response.json({content:body,encoding:"base64"}) : Response.json({}, {status:404});
    });
    await git.publish(row);
    assert.ok(collided);
    await git.publish(row);
});
