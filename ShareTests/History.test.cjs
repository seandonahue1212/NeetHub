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
