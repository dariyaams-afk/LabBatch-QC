'use strict';
const $ = id => document.getElementById(id);
const all = selector => [...document.querySelectorAll(selector)];
const examples = JSON.parse($('batches').textContent);
const bytes = id => Uint8Array.from(atob($(id).textContent.trim()), c => c.charCodeAt(0));
const workerUrl = URL.createObjectURL(new Blob([bytes('compiled')], {type:'text/javascript'}));
const fields = ['limit','minimum','curve','xu','yu','note','model'];
const base = {limit:'10', minimum:'2', curve:'C1', xu:'', yu:'', note:'', model:'ols'};
const flags = {
  invalid_replicates:'含无效测定', insufficient_replicates:'有效复测不足',
  rsd_above_limit:'RSD 超限', undefined_rsd:'均值为零，RSD 未定义',
  numeric_range_error:'数值范围异常', no_replicated_levels:'无同浓度复测',
  only_two_levels:'仅两个水平', zero_pure_error:'纯误差为零',
  diagnostic_range_error:'部分指标超出数值范围', diagnostic_denominator_limit:'诊断分母超过预算'
};
const positions = {below_range:'低于下界',above_range:'高于上界',lower_endpoint:'下端点',upper_endpoint:'上端点',interior:'区间内'};
const reasons = {in_range:'计入',rounded_inverse:'计入 · 舍入差',roundoff_recovered:'计入 · 舍入纠正',
  exact_extrapolation:'排除 · 外推',non_finite:'排除 · 直接反算溢出',numeric_underflow:'排除 · 精确反算下溢'};
const catalog = new Map();
const chosen = new Map();
let current, running, doc, result, serial=0, ticket=0, page=0, toastTimer, reportUrl;
let isPaste = false, line = 0, problem = '', editorOriginal = '';
const pageSize = 50;
const dataLimit = 1048576;
const setting = data => Object.fromEntries(fields.map(f => [f,String(data[f] ?? base[f])]));
function node(tag, value, css) {
  const n = document.createElement(tag);
  if (value != null) n.textContent = value;
  if (css) n.className = css;
  return n;
}
function button(label, action, css='link') {
  const b = node('button',label,css);
  b.type='button'; b.onclick=action;
  return b;
}
function icon(id) {
  const ns='http://www.w3.org/2000/svg';
  const s=document.createElementNS(ns,'svg');
  const u=document.createElementNS(ns,'use');
  u.setAttribute('href','#'+id); s.append(u);s.setAttribute('aria-hidden','true');
  return s;
}
function toast(text) {
  clearTimeout(toastTimer);
  $('toast').textContent = text; $('toast').hidden = false;
  toastTimer = setTimeout(()=>{$('toast').hidden=true;},4500);
}
function localCount() { return [...catalog.values()].filter(b=>b.local).length; }
function local(name, source, options=base) {
  const key = 'local-'+(++serial);
  const record = {key, group:key, title:name, caption:'等待计算', origin:'本地导入',
    filename:name, local:true, source, settings:setting(options), initial:setting(options)};
  catalog.set(key,record);
  return record;
}
for (const [key,item] of Object.entries(examples)) {
  catalog.set(key,{...item,key,settings:setting(item),initial:setting(item)});
}
function showMenu(open) {
  document.body.classList.toggle('opened',open);
  $('shade').hidden=!open;
  if (open) $('find-batch').focus();
}
$('menu').onclick=()=>showMenu(true);
$('shade').onclick=$('hide-menu').onclick=()=>showMenu(false);
function list() {
  const target=$('batches-list'), filter=$('batch-filter').value, query=$('find-batch').value.trim().toLowerCase();
  target.replaceChildren();
  const sections=[['本地导入',b=>b.local],['公开数据',b=>b.origin.startsWith('公开')],['合成示例',b=>b.origin==='合成示例']];
  const seen=new Set();
  for (const [name,accept] of sections) {
    let start=true;
    for (const item of catalog.values()) {
      if (!accept(item) || seen.has(item.group)) continue;
      const b=catalog.get(chosen.get(item.group)) || item;
      if (filter==='user'&&!b.local || filter==='real'&&!b.origin.startsWith('公开') ||
          filter==='demo'&&b.origin!=='合成示例' || filter==='review'&&b.status!=='review' ||
          filter==='error'&&b.status!=='error') continue;
      if (![b.title,b.caption,b.filename,b.settings.curve].join(' ').toLowerCase().includes(query)) continue;
      if (start) target.append(node('h3',name));
      start=false; seen.add(item.group);
      const active=b.key===current?.key;
      const link=button('',()=>choose(b,true),'entry'+(active?' active':''));
      if (active) link.setAttribute('aria-current','true');
      const body=node('span'), title=node('b',b.title), subtitle=node('small',b.caption,b.status==='error'?'bad':'');
      body.append(title,subtitle); link.title=b.filename+' · '+b.caption;
      link.append(icon(b.local?'file-icon':'curve-icon'),body); target.append(link);
    }
  }
  if (!seen.size) target.append(node('p','暂无匹配批次','muted'));
  $('clear').hidden=localCount()===0;
}
$('find-batch').oninput=$('batch-filter').onchange=list;
function downloads(enabled) {
  $('export').disabled=$('report').disabled=!enabled;
  for (const b of all('[data-format]')) b.disabled=!enabled;
  closeExport();
}
function cancel() {
  ++ticket;
  if (running) running.cancel();
  running=null;
}
function clearView() {
  downloads(false); result=doc=null;
  $('focus').hidden=true;$('focus').onclick=null;
  $('results').hidden=true;
  $('status').hidden=false;
  $('fix').hidden=$('retry').hidden=true;
  $('rows').replaceChildren(); $('trace').replaceChildren();
  $('preview').removeAttribute('src');
  if (reportUrl) URL.revokeObjectURL(reportUrl);
  reportUrl=null;
  problem='';line=0;
}
function select(batch) {
  current=batch; chosen.set(batch.group,batch.key);
  clearView(); showMenu(false);
  $('context').textContent=batch.origin+'   /   '+batch.filename;
  $('title').textContent=batch.title;
  $('state').textContent='正在本机计算…';
  $('provenance').hidden=!batch.origin.startsWith('公开');
  $('message').textContent='正在计算标曲与批次结果';
  $('reason').textContent='MoonBit 在独立工作线程中处理本批数据。';
  $('edit').disabled=typeof batch.source!=='string' || !!batch.badFile;
  $('find').value=''; $('filter').value='all';page=0;
  list();
}
function errorPage(error) {
  clearView();
  const msg=String(error);
  const m=msg.match(/row (\d+)/i); line=m?Number(m[1]):0;
  const help=[
    [/browser limit|1 MiB/,'网页仅支持 1 MiB 以内、最多 5,000 行的 CSV。请用 CLI 处理更大的批次。'],
    [/invalid QC settings|minimum replicate|RSD threshold|metadata/,'检查质控阈值、最少有效次数或备注长度。'],
    [/invalid curve/,'请填写非空的标曲标识。'],
    [/UTF-8/,'请将文件另存为 UTF-8 编码后重新导入。'],
    [/expected four fields/,'当前为 OLS，应有四列。若已给出第五列权重，请在参数中选择 WLS。'],
    [/expected five fields/,'WLS 要求五列，样品行末也要保留空权重列。'],
    [/expected kind|missing header/,'请核对表头和列顺序。'],
    [/sample weight/,'未知样的权重必须留空。'],
    [/weight/,'每个标准点都需要有效的正十进制权重。'],
    [/at least three/,'至少需要三条标准记录。'],
    [/negative concentration/,'标准浓度不能为负。'],
    [/sample concentration/,'未知样的浓度列应留空。'],
    [/invalid decimal|incomplete decimal|characters in a number/,'检查数值的小数点和科学计数法。'],
    [/quote/,'检查引号是否闭合，字段内双引号须写成两个双引号。'],
    [/degenerate/,'请核对浓度水平、响应变化与斜率。']
  ].find(([pattern])=>pattern.test(msg));
  problem=(help?help[1]+' ':'')+msg;
  $('state').textContent=line?'第 '+line+' 行需检查':'未生成报告';
  $('message').textContent='本批数据无法计算';
  $('reason').textContent=problem;
  $('fix').hidden=!current.source || typeof current.source!=='string';
  $('retry').hidden=!!current.badFile;
  $('edit').disabled=!!current.badFile;
  current.status='error'; if(current.local)current.caption=$('state').textContent;
  list();
}
// One active job and one set of rendered exports, even when many files are selected.
function calculate(batch, levels=false) {
  return new Promise(resolve=>{
    const w=new Worker(workerUrl);
    let done=false;
    const finish=data=>{
      if (done) return;
      done=true; clearTimeout(timer); w.terminate();
      if (running?.worker===w) running=null;
      resolve(data);
    };
    const timer=setTimeout(()=>finish({error:'计算超时，已停止本地线程。请缩小批次或使用 CLI。'}),30000);
    running={worker:w,cancel:()=>finish(null)};
    w.onmessage=event=>finish(event.data);
    w.onerror=()=>finish({error:'无法载入计算核心，请使用最新版 Chrome、Edge 或 Firefox。'});
    w.postMessage({source:batch.source,settings:batch.settings,levels});
  });
}
async function choose(batch, scroll=false, pending=[]) {
  cancel(); const token=ticket;
  if (scroll) window.scrollTo(0,0);
  for (const item of [...pending,batch]) {
    if (item===batch) select(item);
    else $('state').textContent='正在核对 '+item.filename;
    let response;
    try {
      response=item.badFile ? {error:item.badFile,badFile:true} : await calculate(item);
    } catch (e) {response={error:String(e)};}
    if (!response || token!==ticket) return;
    if (typeof response.source==='string') item.source=response.source;
    if (response.badFile) {item.source='';item.badFile=response.error;}
    if (response.error) {
      item.status='error';if(item.local)item.caption='计算出错';
      if(item===batch) errorPage(response.error);
    } else {
      const data=JSON.parse(response.json);
      const count=data.quality.filter(q=>q.flags.length).length;
      item.status=count?'review':'ok';
      if(item.local)item.caption=count?'需复核 '+count+' 组':'未触发分组规则';
      if(item===batch) {
        result=response; doc=data; $('edit').disabled=false;
        try { render(); } catch (error) { console.error(error); errorPage('报告渲染失败，请检查输入。'); }
      }
    }
    list();
  }
}
$('retry').onclick=()=>choose(current);
$('clear').onclick=()=>{
  if (!confirm('移除全部已导入和已编辑的本地批次？尚未保存的编辑将丢失。原文件不受影响。')) return;
  for (const [key,b] of catalog) if(b.local){catalog.delete(key);chosen.delete(key);}
  $('find-batch').value='';$('batch-filter').value='all';$('text').value='';editorOriginal='';
  for(const f of fields) $(f).value=base[f];
  choose(catalog.get('hg_s2'));
};
function fmt(x, digits=6) {
  if(x===undefined || x===null)return '—';
  if (x===0) return '0';
  const short=String(Number(x.toPrecision(digits)));
  return short==='1'&&x<1&&x>0 ? String(x):short;
}
const full = x=>x==null?'—':String(x);
function metric(name,display,title,css) {
  const box=node('div'), value=node('b',display,css);
  value.title=title??display; box.append(node('span',name),value); $('metrics').append(box);
}
function render() {
  const {fit:f,trace:t,samples,quality}=doc, d=t.diagnostics, weighted=!!t.weighting;
  const used=samples.filter(p=>p.valid).length, count=quality.filter(q=>q.flags.length).length;
  $('state').textContent='计算完成　'+t.curve_id+'　 / 　'+f.n+' 条标准记录，'+d.levels+' 个浓度水平';
  $('model-tag').textContent=weighted?'WLS':'OLS';
  const special=current.cells && current.group==='hg_s2' ? quality.find(q=>q.sample_id==='S2+3') : quality.find(q=>q.flags.length);
  if(special){
    const jump=$('focus');
    jump.hidden=false; jump.className=special.flags.length?'':'stable';
    jump.textContent=special.sample_id+'  ·  '+special.n_valid+'/'+special.n_total+' 计入  ·  '+(special.flags.length?'查看原因':'核对模型变化')+' →';
    jump.onclick=()=>measurements(special);
  }
  $('formula').textContent='y = '+fmt(f.slope)+' x '+(f.intercept<0?'−':'+')+' '+fmt(Math.abs(f.intercept));
  $('formula').title='slope = '+f.slope+', intercept = '+f.intercept;
  $('compare').hidden=!current.cells;
  for (const b of all('[data-model]')) b.setAttribute('aria-pressed',String(b.dataset.model===current.settings.model));
  $('response-label').textContent=t.y_unit?'实测响应 ('+t.y_unit+')':'实测响应';
  for (const field of all('.axis')) field.textContent='浓度'+(t.x_unit?' ('+t.x_unit+')':'');
  // Reuse MoonBit's exact same two SVGs. JS never fits a line or computes residuals.
  const charts=new DOMParser().parseFromString(result.html,'text/html').querySelectorAll('.charts svg');
  if(charts.length!==2) throw Error('missing MoonBit plots');
  ['calibration','residuals'].forEach((id,i)=>{
    const chart=document.importNode(charts[i],true);
    for(const c of chart.querySelectorAll('circle[data-row]')){
      c.setAttribute('role','button');c.setAttribute('aria-label',c.textContent);
      c.setAttribute('tabindex',f.n<=40?'0':'-1');
      c.onclick=()=>standards(Number(c.dataset.row));
      c.onkeydown=e=>{if(['Enter',' '].includes(e.key)){e.preventDefault();c.onclick();}};
    }
    $(id).replaceChildren(chart);
  });
  $('metrics').replaceChildren();
  metric(weighted?'加权 R²':'R²',fmt(f.r2),String(f.r2));
  metric('标曲区间',fmt(f.min_x)+' – '+fmt(f.max_x), f.min_x+' – '+f.max_x+' '+t.x_unit);
  metric('残差 SD',fmt(d.residual_sd,5),full(d.residual_sd));
  metric('失拟 F ('+d.df_lack_of_fit+', '+d.df_pure_error+')',fmt(d.lack_of_fit_f,5),full(d.lack_of_fit_f));
  metric('计入 / 未知样测定',samples.length?used+' / '+samples.length:'无未知样',null,used<samples.length?'review':'');
  $('warning').textContent=current.positions ? '横轴是对数浓度，0 对应 1 nM。每个点为同一基底的 5 个测点均值。' : current.cells ? (weighted ? '跨批估计的权重仅作敏感性分析。计入数不能证明准确度提高。' : '同一水平内重复性较好，水平间残差仍有结构。定量前需复核线性。') : weighted ? '标准点按输入权重拟合，样品等权汇总。请核查权重依据及失拟。' :
      d.flags.length?d.flags.map(x=>flags[x]||x).join(' · ')+'。请结合残差判断线性。':'请结合残差和失拟检验判断线性。单看 R² 无法确认工作区。';
  $('validate').textContent=current.cells?'OLS / WLS 留出对照':'整水平留出';
  $('standards').textContent=weighted?'核对标准点与权重 →':'核对标准点 →';
  $('group-count').textContent=quality.length+' 组 · '+count+' 组需复核';
  $('group-count').className=count?'review':'';
  $('mean-unit').textContent='均值'+(t.x_unit?' ('+t.x_unit+')':'');
  $('rule').textContent='RSD 上限 '+doc.rsd_limit_percent+'%  /  至少 '+doc.min_replicates+' 次有效测定。筛选不改变导出内容。';
  $('source-line').textContent=t.note || '只统计区间内的有效读数。请按本实验方法核对阈值和浓度单位。';
  $('samples').hidden=!samples.length;
  filterGroups(); $('status').hidden=true; $('results').hidden=false; downloads(true);
}
for(const b of all('[data-model]')) b.onclick=()=>{
  if (!current.cells || current.settings.model===b.dataset.model)return;
  const other=catalog.get(current.group+(b.dataset.model==='wls'?'_wls':''));
  for(const key of ['limit','minimum','xu','yu']) other.settings[key]=current.settings[key];
  choose(other);
};
function filterGroups(){
  if(!doc)return;
  const query=$('find').value.trim().toLowerCase(), mode=$('filter').value;
  const test={all:()=>true,review:q=>q.flags.length>0,excluded:q=>q.flags.includes('invalid_replicates'),
    high:q=>q.flags.includes('rsd_above_limit'),few:q=>q.flags.includes('insufficient_replicates'),clear:q=>q.flags.length===0};
  const groups=doc.quality.filter(q=>q.sample_id.toLowerCase().includes(query)&&test[mode](q));
  const root=$('rows');root.replaceChildren();
  for(const q of groups.slice(page*pageSize,(page+1)*pageSize)){
    const tr=node('tr',null,q.flags.length?'warn':'');
    tr.append(node('td',q.sample_id),node('td',q.n_valid+' / '+q.n_total));
    for(const [key,label] of [['mean',$('mean-unit').textContent],['sd','样本 SD'],['rsd_percent','RSD (%)']]){
      const td=node('td',fmt(q[key]),key==='rsd_percent'&&q.flags.includes('rsd_above_limit')?'bad':'');
      td.dataset.label=label;td.title=full(q[key]);tr.append(td);
    }
    const tags=node('td');
    for(const s of q.flags.length?q.flags:['未触发规则'])tags.append(node('span',flags[s]||s,'flag'));
    const go=node('td'), trace=button('追溯',e=>{e.stopPropagation();measurements(q);});
    trace.setAttribute('aria-label','追溯 '+q.sample_id);trace.append(icon('arrow'));
    go.append(trace);tr.append(tags,go);tr.onclick=()=>measurements(q);root.append(tr);
  }
  $('empty').hidden=groups.length>0;
  const bar=$('page');bar.replaceChildren();
  if(page>0)bar.append(button('上页',()=>{page--;filterGroups();}));
  bar.append(node('span','筛选结果 '+groups.length+' 组'+(groups.length>pageSize?' · 第 '+(page+1)+' 页':'')));
  if((page+1)*pageSize<groups.length)bar.append(button('下页',()=>{page++;filterGroups();}));
}
$('find').oninput=$('filter').onchange=()=>{page=0;filterGroups();};
function details(title,info){
  $('detail-title').textContent=title;
  $('detail-info').textContent=info;
  $('trace').replaceChildren();
}
function record(record, heading, text, marker, warn=false, focus=false){
  const {row}=record.observation;
  const box=node('article',null,'item'+(warn?' warn':'')+(focus?' now':''));
  const header=node('div',null,'row');
  const ref=row===record.end_row?row:row+'–'+record.end_row;
  header.append(node('b','第 '+ref+' 行 · '+heading),node('span',marker,warn?'bad':''));
  box.append(header,node('p',text),node('code',record.raw_record));
  const cell=current.cells?.[row-2];
  if(cell){
    box.append(node('span',cell.raw_sheet+'!'+cell.raw_cell+'　↔　'+cell.check_sheet+'!'+cell.check_cell+
      '　 / 　原标签 '+cell.raw_label+'　 / 　XML '+cell.raw_xml,'source'));
  }
  if(current.positions){
    const areas=current.positions[record.observation.id];
    if(areas)box.append(node('span','同一基底 5 个位置的积分面积　'+areas.join(' / '),'source'));
  }
  $('trace').append(box);
}
function showDetail() {
  $('detail').showModal(); $('detail').scrollTop=0;
  $('trace').querySelector('.now')?.scrollIntoView({block:'center'});
}
function measurements(group){
  const id=group.sample_id;
  details('逐次反算 · '+id,'标曲 '+doc.trace.curve_id+'　 / 　计入 '+group.n_valid+' / '+group.n_total+
     '　 / 　均值 '+full(group.mean)+' '+doc.trace.x_unit+'。范围判定使用原始十进制数据。');
  const records=doc.trace.records.filter(r=>r.observation.kind==='sample');
  const matches=doc.samples.map((s,i)=>({s,i})).filter(x=>x.s.sample_id===id);
  function more(first=0) {
    $('trace').querySelector('.more')?.remove();
    for(const {s,i} of matches.slice(first,first+pageSize)){
      const d=doc.trace.decisions[i];
      record(records[i],positions[d.position]||d.position,
        '响应 '+s.response+'　 / 　直接反算 '+full(s.concentration)+'　 / 　精确式估计 '+full(d.estimate)+
        '　 / 　统计采用 '+full(d.used)+(d.classification_changed?'　 / 　浮点范围判断与精确判号不一致':''),
        reasons[d.reason]||d.reason,!s.valid);
    }
    if(first+pageSize<matches.length)$('trace').append(button('加载更多测定',()=>more(first+pageSize),'link more'));
  }
  more(); showDetail();
}
function standards(selected){
  const t=doc.trace, d=t.diagnostics;
  details('标准点与残差', '标曲 '+t.curve_id+'　 / 　SSE '+full(d.sse)+'　 / 　纯误差平方和 '+full(d.pure_error_ss)+
    '　 / 　失拟平方和 '+full(d.lack_of_fit_ss)+'。'+(t.weighting?'权重以输入原值显示，平方和采用均值归一为 1 的权重。':'各行等权。')+
    d.flags.map(s=>flags[s]||s).join(' · '));
  const records=t.records.filter(r=>r.observation.kind==='standard');
  const start=selected?doc.standards.findIndex(s=>s.row===selected):0;
  function show(first) {
    $('trace').replaceChildren();
    if(first>0)$('trace').append(button('上一页',()=>show(first-pageSize)));
    for (let i=first;i<Math.min(first+pageSize,doc.standards.length);i++){
      const s=doc.standards[i];
      record(records[i],s.id,'浓度 '+s.concentration+'　 / 　实测 '+s.observed+'　 / 　拟合 '+s.predicted+
        '　 / 　残差 '+s.residual, t.weighting?'权重 '+t.weighting.weights[i]:'等权',false,s.row===selected);
    }
    if(first+pageSize<doc.standards.length)$('trace').append(button('下一页',()=>show(first+pageSize)));
    $('detail').scrollTop=0;
  }
  show(Math.max(0,Math.floor(start/pageSize)*pageSize)); showDetail();
}
$('standards').onclick=()=>standards();
let validationJson=null;
const missing={
  no_interior_levels:'仅有两个浓度水平，缺少内部水平。',
  incomplete_interior_folds:'部分内部水平留出后无法拟合，未给出综合误差。',
  mae_denominator_limit:'综合误差所需分母过大，请核对各水平结果。',
  mae_numeric_range:'综合误差超出数值范围。'
};
function showFolds(cv,root){
  root.replaceChildren();
  const grid=node('div',null,'scroll'),table=node('table'),head=node('thead'),labels=node('tr');
  for(const text of ['标准浓度','移去行号','训练行数','留出 MAE','区间位置'])labels.append(node('th',text));
  head.append(labels);table.append(head);
  const body=node('tbody');table.append(body);
  for(const f of cv.folds){
    const tr=node('tr',null,f.endpoint?'muted':'');
    const pos=f.readings.map(r=>positions[r.position]||r.position);
    const reason=f.unavailable || (pos.every(s=>s===pos[0])?pos[0]:pos.join(' / '));
    tr.append(node('td',full(f.concentration)+(f.endpoint?' · 端点':'')),
      node('td',f.rows.join(', ')),node('td',full(f.fit?.n)),node('td',fmt(f.mae)),node('td',reason));
    body.append(tr);
  }
  grid.append(table);
  root.append(node('h3',cv.model.toUpperCase()+' 逐水平结果'),grid);
  if(cv.unavailable)root.append(node('p',missing[cv.unavailable]||cv.unavailable,'alert'));
}
$('validate').onclick=async()=>{
  if (!result) return;
  const token=ticket;
  const body=$('validation-result');
  validationJson=null;$('save-validation').disabled=true;
  $('validation-note').textContent='每行保留估计、误差和落区。';
  body.replaceChildren(node('p','正在本机验证…'));
  $('validation').showModal();$('validation').scrollTop=0;
  try{
    const inputs=current.cells?[catalog.get(current.group),catalog.get(current.group+'_wls')]:[current];
    const scores=node('div',null,'scores'),table=node('div',null,'fold-table');
    for(const item of inputs){
      const response=await calculate(item,true);
      if(!response || token!==ticket || !$('validation').open)return;
      if(response.error)throw Error(response.error);
      const cv=JSON.parse(response.validation);
      const score=node('div');
      score.append(node('small',cv.model.toUpperCase()+' · 内部 MAE'+(current.settings.xu?' ('+current.settings.xu+')':'')),
        node('b',fmt(cv.interior_mae)),node('span',cv.interior_n+' 条内部标准　/　'+cv.interior_extrapolations+' 条反算外推'));
      scores.append(score);
      if(item===current){validationJson=response.validation;showFolds(cv,table);}
    }
    body.replaceChildren(scores);
    if(current.cells)body.append(node('p','WLS 权重来自另一批各水平的三次读数，仅作敏感性分析。误差越小，表示这些留出标准反算得越接近已知浓度。两种结果都不能证明未知样真值。','muted'));
    body.append(table);$('save-validation').disabled=!validationJson;
  }catch(error){
    if(token===ticket)body.replaceChildren(node('p',String(error),'alert'));
  }
};
$('validation').onclose=()=>{if(running)cancel();validationJson=null;$('validation-result').replaceChildren();};
$('save-validation').onclick=()=>{if(validationJson)save('LabBatch-'+current.settings.model+'-validation.json',validationJson,'application/json;charset=utf-8');};
$('provenance').onclick=()=>{
  const out=$('origin-info');out.replaceChildren();
  const paragraphs=current.cells?[
    'Yasmin Nur Fadhilah、Hermin Sulistyarti 和 Adam Wiryawan（2026）。Mendeley Data V1，DOI 10.17632/b2g644nf5z.1。使用 Sample and Recovery Measurement.xlsx 的可见工作表。',
    '每批有 6 个浓度水平，各 3 条吸光度记录。未加标样和加标 1、2、3 mg/L 的测定液各 3 条。两套标曲分别拟合，不合批。原表零加标行引用原样，避免重复计数。',
    '原表按空白减吸光度，再除以固定值。这里使用原始 Abs，拟合带截距的负斜率直线。只报告测定液浓度，不推断化妆品含量。点击标准点或追溯样品，可核对原表单元格。',
    'Raw S2 的加标标签写作 s1，九条数值与 SMPL 2 一一相符。分组采用 SMPL 2，保留原标签。样品身份仍需原作者确认。',
    'WLS 切换到另一个输入文件。它用另一批各浓度的三次读数估计相对逆方差权重，仅用于敏感性分析。每个方差只有 2 个自由度。请核查显著的残差结构，不凭高 R² 或更多的计入数选择模型。'
  ]:current.positions?[
    'Seong Youl Lee、Hyunseob Lim 和 Ji-Hyoung Ha（2026）。Mendeley Data V1，DOI 10.17632/fdkcn5m5fh.1。',
    '顶空 SERS 水基质 AITC 的 3 批已知加标数据。每批 7 个浓度，每个基底 5 个测点的峰面积先平均，保留 21 个实验单位。点击标准点可查看 5 个源数值。这里没有真实未知样。',
    '横轴为 log10(c / 1 nM)。零对应 1 nM，6 对应 1 mM。MAE 与反算均为对数单位，不能直接读成 nM。此处做等权复算，未重现原文全部模型。'
  ]:['Hongguang Dai (2026). Calibration curve for Pb(II) concentration, Table 1. Mendeley Data V1, DOI 10.17632/6wyth849b8.1。570 nm 吸光度，浓度 mg/L。转录增加了 ID 和类型。原表只有标准点。'];
  paragraphs.push('数据许可为 CC BY 4.0，https://creativecommons.org/licenses/by/4.0/ 。本页重新编排数据、拟合并绘图。');
  for(const text of paragraphs)out.append(node('p',text));
  $('origin').showModal();
};
function putSettings(data){ for(const field of fields) $(field).value=data[field]; }
$('open-settings').onclick=()=>{$('model').disabled=!current.local;putSettings(current.settings);$('settings').showModal();};
$('reset').onclick=()=>putSettings(current.initial);
$('config').onsubmit=e=>{
  e.preventDefault();
  current.settings=Object.fromEntries(fields.map(f=>[f,$(f).value]));
  $('settings').close();
  choose(current);
};
function closeExport(){
  $('choices').hidden=true;$('export').setAttribute('aria-expanded','false');
}
$('export').onclick=()=>{
  $('choices').hidden=!$('choices').hidden;
  $('export').setAttribute('aria-expanded',String(!$('choices').hidden));
  if(!$('choices').hidden)$('save-html').focus();
};
document.addEventListener('click',e=>{if(!e.target.closest('.popup'))closeExport();});
document.addEventListener('keydown',e=>{
  if(e.key==='Escape'){
    if(!$('choices').hidden){closeExport();$('export').focus();}
    else if(document.body.classList.contains('opened'))showMenu(false);
  }
});
function save(name,content,type){
  const url=URL.createObjectURL(new Blob([content],{type}));
  const a=document.createElement('a');a.href=url;a.download=name;
  document.body.append(a);a.click();a.remove();
  setTimeout(()=>URL.revokeObjectURL(url),60000);
}
for(const b of all('[data-format]')) b.onclick=()=>{
  if(!result)return;
  closeExport();
  const format=b.dataset.format;
  const name=doc.trace.curve_id.normalize('NFC').replace(/[^a-z0-9\u3400-\u9fff_-]/gi,'-').slice(0,60)||'C1';
  save('LabBatch-'+name+'.'+format,result[format],({csv:'text/csv',html:'text/html',json:'application/json'})[format]+';charset=utf-8');
};
$('report').onclick=()=>{
  if (!result) return;
  reportUrl=URL.createObjectURL(new Blob([result.html],{type:'text/html;charset=utf-8'}));
  $('preview').src=reportUrl;$('paper').showModal();
};
$('paper').onclose=()=>{
  $('preview').removeAttribute('src');
  if(reportUrl)URL.revokeObjectURL(reportUrl);
  reportUrl=null;
};
function guide(){
  $('header-guide').textContent='kind,id,concentration,response'+($('input-model').value==='wls'?',weight':'');
}
$('input-model').onchange=guide;
function lines(){
  const content=$('text').value;
  // Bound the gutter even when an untrusted paste consists entirely of line breaks.
  const total=content.split('\n',5001).length;
  $('lines').textContent=Array.from({length:total},(_,i)=>i+1).join('\n');
  $('lines').scrollTop=$('text').scrollTop;
}
function editor(paste){
  isPaste=paste;
  $('editor-title').textContent=paste?'粘贴一个新批次':'查看与编辑 CSV';
  $('text').value=paste?'':current.source;
  editorOriginal=$('text').value;
  $('editor-hint').hidden=paste||!problem;$('editor-hint').textContent=problem;
  $('input-model').value=paste?'ols':current.settings.model;
  guide();$('editor').showModal();$('text').focus();lines();
  if(!paste&&line>0){
    const a=$('text').value.split('\n');
    const start=a.slice(0,line-1).reduce((n,s)=>n+s.length+1,0);
    $('text').setSelectionRange(start,start+(a[line-1]||'').length);
    $('text').scrollTop=Math.max(0,line-4)*23;
  } else $('text').scrollTop=0;
}
$('edit').onclick=$('fix').onclick=()=>editor(false);
$('paste').onclick=()=>editor(true);
$('text').oninput=lines;
$('text').onscroll=()=>{$('lines').scrollTop=$('text').scrollTop;};
$('source-out').onclick=()=>save('batch-input.csv',!isPaste&&$('text').value===editorOriginal?current.source:$('text').value,'text/csv;charset=utf-8');
$('apply').onclick=()=>{
  const edited=$('text').value, model=$('input-model').value;
  function hint(message){$('editor-hint').hidden=false;$('editor-hint').textContent=message;}
  if (!edited.trim())return hint('请输入表头、标准行和可选的样品行。');
  if(new Blob([edited]).size>dataLimit)return hint('粘贴内容超过 1 MiB，请使用 CLI。');
  let next=current;
  if (isPaste || (!current.local && (edited!==editorOriginal || model!==current.settings.model))) {
    if(localCount()>=8)return hint('已达 8 个本地批次。请先保存需要的报告并清除本地批次。');
    const opts=isPaste?{...base,model}:{...current.settings,model,
      note:('编辑自 '+current.filename+'，已修改。'+current.settings.note).slice(0,512)};
    next=local(isPaste?'粘贴批次 '+(serial+1)+'.csv':'已编辑 '+current.filename,edited,opts);
    $('find-batch').value='';$('batch-filter').value='all';
  } else {
    if(edited!==editorOriginal)next.source=edited;
    next.settings.model=model;
  }
  $('editor').close();choose(next,true);
};
$('editor').onclose=()=>{$('text').value='';editorOriginal='';$('lines').textContent='';};
async function importFiles(files){
  if (!files.length) return;
  if(files.length+localCount()>8)return toast('最多保留 8 个本地批次。此次未导入文件。');
  if(files.some(f=>f.size>dataLimit))return toast('文件超过 1 MiB。此次未导入，请使用 CLI。');
  cancel(); const token=ticket;
  clearView();$('message').textContent='正在读取本地文件';$('reason').textContent='文件不会上传。';
  $('state').textContent='正在读取…';
  try{
    const buffers=await Promise.all(files.map(file=>file.arrayBuffer()));
    if(token!==ticket)return;
    const items=files.map((file,i)=>local(file.name,buffers[i]));
    $('find-batch').value='';$('batch-filter').value='all';
    await choose(items[0],true,items.slice(1));
  }catch(e){if(token===ticket){toast('无法读取文件。本次导入已取消。');choose(current);}}
}
$('upload').onclick=()=>$('file').click();
$('file').onchange=e=>{const files=[...e.target.files];e.target.value='';importFiles(files);};
document.addEventListener('dragover',e=>{
  e.preventDefault(); if(!document.querySelector('dialog[open]') && e.dataTransfer.types.includes('Files'))$('drop').hidden=false;
});
document.addEventListener('dragleave',e=>{if(!e.relatedTarget)$('drop').hidden=true;});
document.addEventListener('drop',e=>{
  e.preventDefault();$('drop').hidden=true;
  if(!document.querySelector('dialog[open]'))importFiles([...e.dataTransfer.files]);
});
$('help').onclick=()=>$('guide').showModal();
$('licence-btn').onclick=()=>save('LabBatch-LICENSE-NOTICE.txt',bytes('notices'),'text/plain;charset=utf-8');
for(const b of all('[data-close]')){b.setAttribute('aria-label','关闭');b.onclick=()=>b.closest('dialog').close();}
window.addEventListener('pagehide',e=>{if(!e.persisted){cancel();URL.revokeObjectURL(workerUrl);if(reportUrl)URL.revokeObjectURL(reportUrl);}});
choose(catalog.get('hg_s2'));
