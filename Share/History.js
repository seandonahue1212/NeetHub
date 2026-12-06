// Safari runs this only when the user chooses NeetHub in the share sheet.
// Return a problem ID and visible dates only. Never read editor text or session data.
var ExtensionPreprocessingJS = {
    run: function (args) {
        const finish = (slug = "", dates = []) => args.completionFunction({slug, dates});
        try {
            const page = new URL(document.location.href);
            const path = page.pathname.match(/^\/problems\/([a-zA-Z0-9_-]+)\/history\/?$/);
            if (page.protocol !== "https:" || !["neetcode.io", "www.neetcode.io"].includes(page.hostname) || !path) {
                return finish();
            }
            const dates = new Set();
            const visible = el => el.getClientRects().length > 0 && getComputedStyle(el).visibility !== "hidden";
            const text = el => (el.innerText || "").trim();
            const accepted = el => visible(el) && /^Accepted$/i.test(text(el));
            const date = /\b(\d{1,2}\/\d{1,2}\/\d{4}(?:[ \t]+\d{1,2}:\d{2}(?::\d{2})?)?)(?![ \t]*[ap]m)\b/i;
            // Support a dated history table when the page provides one.
            for (const row of document.querySelectorAll('tr,[role="row"]')) {
                if (!visible(row)) continue;
                const cells = [...row.querySelectorAll('td,[role="cell"]')];
                if (!cells.some(accepted)) continue;
                const values = cells.filter(visible).map(text).filter(t => t.match(date)?.[0] === t);
                if (values.length === 1) dates.add(values[0]);
            }
            // A single submission detail has an Accepted heading and Submitted at field.
            for (const title of document.querySelectorAll('h1,h2,h3,h4,h5,h6,[role="heading"]')) {
                if (!accepted(title)) continue;
                let parent = title.parentElement;
                for (let depth = 0; parent && depth < 5; depth++, parent = parent.parentElement) {
                    if (parent === document.body || parent.querySelector('textarea,[contenteditable="true"],.monaco-editor')) break;
                    const labels = text(parent).split(/Submitted at\s*:\s*/i);
                    if (labels.length > 2) break;
                    if (labels.length === 2) {
                        const value = labels[1].match(date);
                        if (value && value.index === 0 && !/^\s*(?:[ap]m|:)/i.test(labels[1].slice(value[0].length))) dates.add(value[0]);
                        break;
                    }
                }
            }
            finish(path[1], [...dates].slice(0, 1000));
        } catch (_) { finish(); }
    }
};
