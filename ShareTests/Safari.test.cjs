const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const vm = require('node:vm');
const source = file => fs.readFileSync(__dirname + '/../Safari/' + file, 'utf8');

test('Safari permissions cover only NeetCode, and the bridge trusts the sender tab', async () => {
    const manifest = JSON.parse(source('manifest.json'));
    assert.deepEqual(manifest.permissions, ['nativeMessaging']);
    assert.deepEqual(manifest.host_permissions, ['https://neetcode.io/*', 'https://www.neetcode.io/*']);
    assert.deepEqual(manifest.content_scripts[0].matches, manifest.host_permissions);
    let route;
    const runtime = {onMessage:{addListener: f => { route = f; }}, sendNativeMessage: (_, m) => m};
    vm.runInNewContext(source('background.js'), {browser:{runtime}});
    const msg = {action:'check', tab:'fake'};
    const sender = {tab:{id:5}, url:'https://neetcode.io/', frameId:0};
    assert.equal(route(msg, sender).tab, '5');
    assert.equal(route(msg, {...sender, frameId:1}), undefined);
    assert.equal(route(msg, {...sender, url:'https://neetcode.io.attacker.example/'}), undefined);
    assert.equal(route({action:'unknown'},sender), undefined);
});

async function simulate({session, states, href='https://neetcode.io/', failure=false}) {
    const actions = [], banner = {}, steps = [...states];
    const mock = {documentElement:{appendChild(){}}, createElement:()=>Object.assign(banner,
        {setAttribute(){},style:{},attachShadow:()=>({appendChild(){}})}),
        querySelector:()=>null, querySelectorAll:()=>[{getClientRects:()=>[1],click:()=>actions.push('open')}]};
    const api = {settingsPage: page=> page.pathname.includes('profile'),
        accountState:()=>{ assert.ok(steps.length); return steps.shift(); },
        scan: async (_,sync,progress)=>{
            actions.push('scan:' + sync);
            progress(1,2);
            if (failure) throw Error('incomplete');
            return {days:2};
        }};
    const sendMessage = msg => {
        actions.push(msg.action);
        if (msg.action === 'check') return session;
        assert.equal(msg.request,session.request);
        assert.equal(msg.report.days,2);
        return {saved:2,sync:true};
    };
    const window = {};
    window.top = window;
    await vm.runInNewContext(source('import.js'), {window,document:mock,URL,location:{href,
        replace:u=>actions.push(u)},browser:{runtime:{sendMessage}},LeetBoardActivity:api,setTimeout:f=>f()});
    return {actions, text:banner.textContent};
}

test('ordinary browsing does not inspect activity or interact with sign-in', async () => {
    const state = await simulate({session:{active:false}, states:[]});
    assert.deepEqual(state.actions,['check']);
    assert.equal(state.text,undefined);
    const oauth = await simulate({states:[],href:'https://neetcode.io/__/auth/handler'});
    assert.deepEqual(oauth.actions,[]);
});

test('one login resumes on the settings page and automatically saves once', async () => {
    const session = {active:true,request:'foo',requiresRepo:true};
    const first = await simulate({session,states:['login','login','signedIn','signedIn']});
    assert.deepEqual(first.actions,['check','open','/profile/github#github-integration']);
    const ready = 'ready:example/repo';
    const last = await simulate({session,states:['loading','local',ready,ready],href:'https://neetcode.io/profile/github'});
    assert.deepEqual(last.actions,['check','scan:true','save']);
    assert.match(last.text,/2 accepted solves saved/);
});

test('local setup stays private, incomplete dates never reach storage', async () => {
    const session = {active:true,request:'foo',local:true};
    const states = ['ready:a/b','ready:a/b'];
    assert.deepEqual((await simulate({session,states})).actions,['check','scan:false','save']);
    assert.deepEqual((await simulate({session,states,failure:true})).actions,['check','scan:false']);
});
