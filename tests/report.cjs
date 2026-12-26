// Run after the optimizer CLI. No browser driver, npm packages or network needed.
const assert=require('node:assert/strict');
const fs=require('node:fs');
const vm=require('node:vm');
const file=process.argv[2]||'results/optimizer/Survey2Evidence_Optimizer.html';
const html=fs.readFileSync(file,'utf8');
const scripts=[...html.matchAll(/<script[^>]*>([\s\S]*?)<\/script>/g)].map(m=>m[1]);
assert.equal(scripts.length,2);
const data=JSON.parse(scripts[0]);
const makeElement=()=>({children:[],clientWidth:625,add(x){this.children.push(x)},
  append(x){this.children.push(x)},replaceChildren(){this.children=[]},
  setAttribute(k,v){this[k]=v}});
const nodes=Object.fromEntries([...html.matchAll(/\sid="(\w+)"/g)].map(m=>[m[1],makeElement()]));
nodes.data.textContent=scripts[0];
let resize;
const context={document:{getElementById:k=>nodes[k],createElement:makeElement},
               window:{addEventListener:(name,fn)=>{if(name==='resize')resize=fn}},
               Option:function(label,value){this.label=label;this.value=value}};
vm.runInNewContext(scripts[1],context);
const max=Math.max(...data.policies.map(p=>p.new_codes));
assert.equal(+nodes.budget.max,max);
assert.equal(nodes.items.children.length,data.items.length);
assert.equal(nodes.queries.children.length,data.queries.length);
assert.equal(nodes.inspect.children.length,data.policies.length);
let checks=0;
for (const mode of ['mixed','sql','codes']) {
  nodes[mode].onclick();
  for(let n=0;n<=max;n++) {
    nodes.budget.value=n;
    nodes.budget.oninput();
    const best=data.policies.filter(p=>p.new_codes<=n)
      .sort((a,b)=>b.score[mode]-a.score[mode] || a.new_codes-b.new_codes ||
          a.rule_edits-b.rule_edits || a.rows-b.rows || a.id-b.id)[0];
    assert.equal(+nodes.inspect.value,best.id);
    const name=nodes.choice.textContent;
    for(const scenario of ['complete','gap']){
      nodes[scenario].onclick();
      assert.equal(nodes.choice.textContent,name);
      assert.equal(+nodes.exact.textContent,best.valid[scenario][mode]);
      const unsupported = mode === 'sql' ? 0 : data.n_sites * data.queries.filter(
        q => q.requires.some(key => !best.selected.includes(key))).length;
      const changed = data.max_score[mode] - best.valid[scenario][mode] - unsupported;
      assert.ok(changed >= 0);
      assert.ok(nodes.comparison.textContent.endsWith(unsupported+' unsupported · '+changed+' with changed membership'));
      assert.equal(nodes.compare.children.length,3);
      assert.ok(!/NaN|undefined|Infinity/.test(nodes.plot.innerHTML));
      checks++;
    }
    for (const p of data.policies) {
      nodes.inspect.value=String(p.id);
      nodes.inspect.onchange();
      assert.equal(nodes.choice.textContent,name);
      assert.equal(+nodes.inspect.value,p.id);
    }
    nodes.plot.onclick({target:{dataset:{id:String(best.id)}}});
    assert.equal(nodes.choice.textContent,name);
  }
}
nodes.plot.clientWidth=320;
resize();
assert.ok(!/NaN|undefined|Infinity/.test(nodes.plot.innerHTML));
nodes.reset.onclick();
assert.equal(+nodes.budget.value,data.default_budget);
assert.equal(nodes.mixed['aria-pressed'],'true');
assert.equal(nodes.complete['aria-pressed'],'true');
// The public walkthrough quotes the default study. Other reports can use a
// different seed, sample size or budget and only need the general checks above.
if(file==='_site/optimizer.html'){
  assert.equal(+nodes.budget.value,4);
  assert.equal(+nodes.exact.textContent,38);
  assert.equal(nodes.total.textContent,' / 48');
  assert.match(nodes.comparison.textContent,/10 unsupported · 0 with changed membership$/);
  nodes.gap.onclick();
  assert.equal(+nodes.exact.textContent,30);
  assert.match(nodes.comparison.textContent,/10 unsupported · 8 with changed membership$/);
  const cgm=nodes.auditBody.children.find(row=>row.children[0].textContent==='Current CGM use');
  assert.deepEqual(cgm.children.slice(1).map(cell=>cell.textContent),
    ['Exact','18 changed','Exact','18 changed']);
  nodes.complete.onclick();
  nodes.sql.onclick();
  nodes.budget.value=0;
  nodes.budget.oninput();
  assert.equal(+nodes.exact.textContent,24);
  assert.equal(nodes.total.textContent,' / 24');
  console.log('Verified the mapping exercise in the step-by-step guide.');
}
console.log('Report logic checks passed for '+checks+' budget/workload/scenario combinations.');
