// Exercise the same scripts that ship to GitHub Pages, without external packages.
const assert = require('node:assert/strict');
const fs = require('node:fs');
const vm = require('node:vm');
const html = fs.readFileSync('_site/index.html', 'utf8');
const scripts = [...html.matchAll(/<script[^>]*>([\s\S]*?)<\/script>/g)].map(m => m[1]);
assert.equal(scripts.length, 2);
const elements = Object.fromEntries([...html.matchAll(/\sid="(\w+)"/g)].map(m => [m[1], {
  textContent: '', options: [],
  add(option) { this.options.push(option); },
  setAttribute(key, value) { this[key] = value; },
}]));
elements.cohorts.textContent = scripts[0];
vm.runInNewContext(scripts[1], {
  document: { getElementById: id => elements[id] },
  Option: function(text, value) { this.text = text; this.value = value; }
});
assert.equal(elements.person.options.length, 12);
assert.equal(elements.size.textContent, 1);
const groups = { report: [1, 2, 7], record: [1, 3, 12], both: [1], either: [1, 2, 3, 7, 12] };
for (const [name, ids] of Object.entries(groups)) {
  elements[name].onclick();
  assert.equal(elements.size.textContent, ids.length);
  for (const k of Object.keys(groups)) assert.equal(elements[k]['aria-pressed'], String(k === name));
  for (const [zone, person] of [['left', 2], ['middle', 1], ['right', 3]]) {
    assert.equal(elements[zone]['data-on'], String(ids.includes(person)));
  }
  for (let id = 1; id <= 12; id++) {
    elements.person.value = String(id);
    elements.person.onchange();
    assert.equal(elements.decision['data-in'], String(ids.includes(id)));
    assert.ok(elements.evidence.textContent && elements.answer.textContent);
  }
}
console.log('Passed 48 cohort membership checks across four evidence rules.');
