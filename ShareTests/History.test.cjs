const test = require('node:test');
const assert = require('node:assert/strict');
const { readFileSync } = require('node:fs');
const { join } = require('node:path');
const vm = require('node:vm');

const script = readFileSync(join(__dirname, '../Share/History.js'), 'utf8');
const url = 'https://neetcode.io/problems/two-integer-sum/history?submissionIndex=3';
function element(innerText, visible = true) {
    return { innerText, getClientRects: () => visible ? [{}] : [], querySelector: () => null };
}
function detail(verdict, date) {
    return { ...element(verdict), parentElement: element(verdict + '\n33 / 33 test cases • Submitted at: ' + date + ' •') };
}
function row(verdict, date, visible) {
    return { ...element('', visible), querySelectorAll: () => [element(verdict), element(date)] };
}
function share(headings, rows = [], href = url) {
    const context = {
        URL, getComputedStyle: () => ({ visibility: 'visible' }),
        document: { location: { href }, querySelectorAll: selector => selector.startsWith('tr') ? rows : headings }
    };
    vm.runInNewContext(script, context);
    let result;
    context.ExtensionPreprocessingJS.run({ completionFunction: output => { result = JSON.parse(JSON.stringify(output)); } });
    return result;
}

test('shares the accepted submission and its local time', () => {
    assert.deepEqual(share([detail('Accepted', '01/22/2025 13:07')]),
        { slug: 'two-integer-sum', dates: ['01/22/2025 13:07'] });
});
test('skips failed, ambiguous and relative results', () => {
    assert.deepEqual(share([detail('Wrong Answer', '12/06/2026'), detail('Accepted', 'yesterday'),
        detail('Accepted', '12/06/2026 • Submitted at: 12/07/2026')]).dates, []);
});
test('extracts only visible accepted history rows and deduplicates', () => {
    assert.deepEqual(share([], [row('Accepted', '07/04/2025'), row('Accepted', '07/04/2025'),
        row('Accepted', '07/08/2025 14:20'), row('Wrong Answer', '07/12/2025'),
        row('Accepted', '07/13/2025', false)]).dates, ['07/04/2025', '07/08/2025 14:20']);
});
test('ignores other sites, non-HTTPS links and other NeetCode pages', () => {
    for (const link of [url.replace('.io', '.io.example.com'), url.replace('https:', 'http:'), url.replace('history', 'question')]) {
        assert.deepEqual(share([detail('Accepted', '12/06/2026')], [], link), { slug: '', dates: [] });
    }
});

function scanner() {
    const context = { URL, setTimeout: fn => setTimeout(fn, 0) };
    vm.runInNewContext(script + '\nthis.scan = LeetBoardActivity;', context);
    return context.scan;
}

test('requires the actual auto-commit filter and the standard repository link', () => {
    const data = {
        '.commit-toggle-row input.toggle-input': {checked:true, disabled:false},
        '.commit-toggle-row .commit-filter-hint': {textContent:'Only accepted submissions will be committed'},
        '.commit-status-filter .dropdown-trigger': {textContent:'Accepted Only'},
        '.bulk-sync-section .dropdown-trigger': {textContent:'Accepted Only'}
    };
    const repo = {href:'https://github.com/example/neetcode-submissions'};
    const doc = { querySelector: key => data[key], querySelectorAll: () => [repo] };
    const scan = scanner();
    assert.equal(scan.settings(doc), 'example/neetcode-submissions');
    data['.commit-status-filter .dropdown-trigger'].textContent = 'All Submissions';
    assert.throws(() => scan.settings(doc), /filter/);
    data['.commit-status-filter .dropdown-trigger'].textContent = 'Accepted Only';
    repo.href = 'https://github.com.attacker.test/foo/bar';
    assert.throws(() => scan.settings(doc), /repository/);
});

test('UTC dates preserve noon and midnight and reject uncertain times', () => {
    const scan = scanner();
    assert.equal(scan.instant('2025-01-02', '12:05 AM'), '2025-01-02T00:05:00Z');
    assert.equal(scan.instant('2025-01-02', '12:05 PM'), '2025-01-02T12:05:00Z');
    assert.equal(scan.instant('2025-01-02', '9:50\u202fPM'), '2025-01-02T21:50:00Z');
    assert.throws(() => scan.instant('2025-01-02', '3 hours ago'));
    assert.throws(() => scan.instant('2025-02-30', '3:20 PM'));
});

// Exercise both scrolling lists and resolve the canonical slug from the row's own action.
function timeline({ mismatch = false, broken = false } = {}) {
    const origin = 'https://neetcode.io';
    const days = Array.from({length:24}, (_, i) => new Date(Date.UTC(2025, 0, 25 - i)).toISOString().slice(0,10));
    let active = 0, dateCount = 20, rowCount = 20;
    const win = {
        location: { pathname:'/activity/' + days[0] }, Event:class {}, scrollTo() {},
        dispatchEvent() { rowCount += 20; },
        open() { throw new Error('a tab must never open'); }
    };
    const choices = days.map((day, i) => ({
        textContent: i ? day : 'Today',
        classList: { contains: () => active === i },
        click() { active = i; win.location.pathname = '/activity/' + day; rowCount = 20; }
    }));
    const menu = { scrollHeight: 345, dispatchEvent() { dateCount = days.length; } };
    const rows = days.map((day,i) => Array.from({length: i === 1 ? 27 : 2}, (_, index) => {
        const ok = index % 2 === 0;
        let link;
        return {
            querySelector(s) {
                if (s === '.status-badge.accepted') return ok ? {textContent:'Accepted'} : null;
                if (s === '.time-text') return {textContent:'9:45 PM'};
            },
            setAttribute(_, val) { link = val; },
            getAttribute() { return link; },
            click() { win.open('/problems/problem-' + index + '/history?submissionIndex=3'); }
        };
    }));
    const root = {
        querySelectorAll(s) {
            if (s.includes('dropdown-item')) return choices.slice(0,dateCount);
            return rows[active].slice(0,rowCount);
        },
        querySelector(s) {
            if (s === '.date-selector .dropdown-menu') return menu;
            if (s === '.date-selector .dropdown-trigger') return {click(){}};
            if (s === '.selected-date') return {textContent: new Date(days[active]).toLocaleDateString('en-US',
                {weekday:'long',year:'numeric',month:'long',day:'numeric',timeZone:'UTC'})};
            if (s === '.error-state') return broken && active === 22;
            if (s === '.activity-content') return {};
            if (s === '.stats-summary .stat-card .stat-value') return {textContent:String(rows[active].length)};
            if (s === '.stat-accepted .stat-value') return {textContent:String(Math.ceil(rows[active].length / 2) + Number(mismatch))};
        }
    };
    const doc = {
        querySelector: () => root, querySelectorAll: s => root.querySelectorAll(s),
        createElement: () => ({remove(){}}),
        documentElement: { scrollHeight:2000, appendChild(el) {
            vm.runInNewContext(el.textContent, {document:doc,window:win});
        }}
    };
    return scanner().activity({contentDocument:doc,contentWindow:win}, origin);
}

test('reads all 24 dates and all 27 rows on a busy day, accepting only matching rows', async () => {
    const result = await timeline();
    assert.equal(result.days, 24);
    assert.equal(result.submissions.length, 37);
    assert.equal(result.submissions.at(-1).timestamp, '2025-01-02T21:45:00Z');
    assert.ok(result.submissions.every(row => row.status === 'Accepted' && +row.problem.split('-')[1] % 2 === 0));
});

test('an inconsistent count or an error late in the scan fails the entire import', async () => {
    await assert.rejects(timeline({mismatch:true}), /incomplete/);
    await assert.rejects(timeline({broken:true}), /incomplete/);
});

test('recognizes signed-in account redirects and waits for the integration to load', () => {
    const scan = scanner();
    const page = new URL('https://neetcode.io/user/example/edit#github-integration');
    const keys = new Map();
    const doc = { querySelector: key => keys.get(key), querySelectorAll: () => [] };
    assert.equal(scan.accountState(doc, page), 'loading');
    keys.set('app-sign-in button.signin-link', {});
    assert.equal(scan.accountState(doc, page), 'login');
    keys.set('app-sign-in .profile-pic-container, app-sign-in [aria-label="Account menu"]', {});
    assert.equal(scan.accountState(doc, page), 'loading');
    assert.equal(scan.accountState(doc, new URL('https://neetcode.io/')), 'signedIn');
    assert.equal(scan.accountState(doc, new URL('https://github.com/')), 'loading');
    keys.set('app-github-integration', {querySelector: () => null,
        querySelectorAll: () => [{textContent: ' Connect GitHub Account '}]});
    assert.equal(scan.accountState(doc, page), 'local');
    keys.set('.commit-toggle-row input.toggle-input', {checked: true});
    keys.set('.commit-toggle-row .commit-filter-hint', {textContent: 'Only accepted submissions will be committed'});
    keys.set('.commit-status-filter .dropdown-trigger', {textContent: 'Accepted Only'});
    doc.querySelectorAll = () => [{href:'https://github.com/example/neetcode-submissions'}];
    assert.equal(scan.accountState(doc, page), 'ready:example/neetcode-submissions');
    keys.get('.commit-toggle-row input.toggle-input').disabled = true;
    assert.equal(scan.accountState(doc, page), 'local');
    assert.equal(scan.settingsPage(new URL('https://neetcode.io/user/example/')), false);
});

async function leetShare(pages, href = 'https://leetcode.com/submissions/') {
    const calls = [];
    const context = {
        URL, document: { location: { href } }, setTimeout: f => f(),
        fetch: async (target, options) => {
            const url = new URL(target);
            assert.equal(url.origin, 'https://leetcode.com');
            assert.equal(options.credentials, 'same-origin');
            assert.doesNotMatch(url.searchParams.get('query'), /\bcode\b|cookie|token/i);
            calls.push(JSON.parse(url.searchParams.get('variables')));
            const page = pages.shift();
            return { ok:true, json:async () => ({data:{
                userStatus:{isSignedIn:true,username:page.username || 'test'},
                submissionList:page
            }}) };
        }
    };
    vm.runInNewContext(script, context);
    let result;
    await context.ExtensionPreprocessingJS.run({completionFunction:value => { result = JSON.parse(JSON.stringify(value)); }});
    return { result, calls };
}

test('LeetCode reads each signed-in page and keeps only accepted times', async () => {
    const good = {id:'1',titleSlug:'two-sum',timestamp:'1711111111',statusDisplay:'Accepted'};
    const { result, calls } = await leetShare([
        {hasNext:true,lastKey:'a',submissions:[good,{...good,id:'2',statusDisplay:'Wrong Answer'}]},
        {hasNext:false,submissions:[{...good,id:'3',statusDisplay:null}]}]);
    assert.deepEqual(calls,[{offset:0,key:null},{offset:2,key:'a'}]);
    assert.deepEqual(result.submissions,[{titleSlug:'two-sum',timestamp:'1711111111',status:'Accepted'}]);
    assert.equal(result.complete,true);
});

test('LeetCode rejects incomplete pages, repeated rows and account changes', async () => {
    const page = {hasNext:true,submissions:[{id:'1'}]};
    for (const tail of [page,{hasNext:false,username:'second',submissions:[]},{hasNext:true,submissions:[]}]) {
        assert.equal((await leetShare([page,tail])).result.kind,'leetcode-error');
    }
    assert.equal((await leetShare([], 'https://leetcode.com.evil/submissions/')).calls.length,0);
});
