'use strict';
// Run with Node 22.13+ after python3 web/build.py and moon build --target wasm.
// All expected downloads are produced afresh by a different backend, never by JS arithmetic.
const {chromium,firefox}=require('playwright-core');
const engine=process.env.QC_ENGINE||'chromium';
assertSupportedEngine(engine);
function assertSupportedEngine(name) {
  if (!['chromium','firefox'].includes(name)) throw Error('QC_ENGINE must be chromium or firefox');
}
const {pathToFileURL}=require('node:url');
const fs=require('node:fs'),path=require('node:path'),http=require('node:http');
const os=require('node:os'),assert=require('node:assert/strict'),cp=require('node:child_process');
const root=path.resolve(__dirname,'..');
const source=process.env.QC_HTML||path.join(__dirname,'dist/index.html');
const tmp=fs.mkdtempSync(path.join(os.tmpdir(),'lab-browser-'));
const cli=path.join(root,'_build/wasm/debug/build/cmd/main/main.wasm');
const isHttp=process.argv.includes('--http');
const shots=process.env.QC_SHOTS;
let counter=0;
function expected(bytes,settings,fmt){
  const input=path.join(tmp,'input '+counter+'.csv'),output=path.join(tmp,(counter++)+'.'+fmt);
  fs.writeFileSync(input,bytes);
  const cmd=['--file',input,'--model',settings.model,'--curve-id',settings.curve,'--rsd',settings.limit,
    '--min-replicates',settings.minimum,'--x-unit',settings.xu,'--y-unit',settings.yu,
    '--note',settings.note,'--format',fmt,'--out',output];
  cp.execFileSync('moonrun',[cli,'--',...cmd],{cwd:root,stdio:'pipe',timeout:30000});
  return fs.readFileSync(output);
}
async function main(){
  const attempts=[],errors=[],serverHits=[];
  const server=http.createServer((req,res)=>{
    serverHits.push(req.method+' '+req.url);
    if(req.method==='GET'&&req.url==='/LabBatch-QC/'){
      res.writeHead(200,{'Content-Type':'text/html; charset=utf-8'});
      fs.createReadStream(source).pipe(res);
    }else{res.writeHead(404);res.end();}
  });
  let browser;
  try{
    if(isHttp)await new Promise(resolve=>server.listen(0,'127.0.0.1',resolve));
    const url=isHttp?'http://127.0.0.1:'+server.address().port+'/LabBatch-QC/':pathToFileURL(source).href;
    const driver=engine==='firefox'?firefox:chromium;
    browser=await driver.launch({executablePath:process.env.QC_BROWSER||undefined,
      headless:true,args:engine==='chromium'?['--disable-background-networking']:[]});
    console.log('browser',browser.version(),process.env.QC_BROWSER?path.basename(process.env.QC_BROWSER):engine,
      isHttp?'loopback /LabBatch-QC/':'file:// offline');
    const ctx=await browser.newContext({viewport:{width:1440,height:1000},locale:'zh-CN',acceptDownloads:true,
      offline:!isHttp,serviceWorkers:'block'});
    await ctx.route('**/*',async route=>{
      const req=route.request(),uri=req.url();
      if(/^https?:/i.test(uri)&&uri!==url){
        attempts.push(req.method()+' '+uri.split('?')[0]);
        await route.abort();
      }else await route.continue();
    });
    const p=await ctx.newPage();
    p.on('pageerror',e=>errors.push(e.message));
    p.on('console',m=>{if(m.type()==='error')errors.push(m.text().slice(0,160));});
    p.setDefaultTimeout(10000);
    await p.goto(url);
    const wait=async curve=>{
      await p.waitForFunction(id=>document.querySelector('#state').textContent.includes('计算完成') &&
        document.querySelector('#state').textContent.includes(id) && !document.querySelector('#results').hidden,curve);
    };
    async function shot(name){
      if(shots){fs.mkdirSync(shots,{recursive:true});await p.screenshot({path:path.join(shots,name+'.png'),fullPage:!await p.locator('dialog[open]').count()});}
    }
    // A fast local CLI can otherwise issue a burst of downloads. Space out
    // distinct user actions, with one click and one real event per file.
    // A missing event still fails immediately at the original timeout.
    let nextDownload=0;
    async function download(selector,label) {
      const remaining=nextDownload-performance.now();
      if(remaining>0)await p.waitForTimeout(Math.ceil(remaining));
      console.log('REQUEST',counter+1,label);
      const [d]=await Promise.all([p.waitForEvent('download'),p.click(selector)]);
      assert.equal(await d.failure(),null);
      const raw=fs.readFileSync(await d.path());
      console.log('RECEIVED',counter+1,d.suggestedFilename(),raw.length,'bytes');
      nextDownload=performance.now()+220;
      return raw;
    }
    async function compare(data,settings) {
      for (const ext of ['html','csv','json']){
        await p.click('#export');
        const bytes=await download('#save-'+ext,settings.curve+' '+ext);
        const ref=expected(data,settings,ext);
        assert(bytes.equals(ref),settings.curve+' '+ext+' bytes differ '+bytes.length+' vs '+ref.length);
      }
    }
    const batches=await p.evaluate(()=>JSON.parse(document.querySelector('#batches').textContent));
    await wait('Hg-S2-OLS'); await shot('overview');
    await p.click('#focus');
    assert.equal(await p.locator('#trace .warn').count(),3);
    assert((await p.innerText('#trace')).includes('Raw S2!E11'));
    assert((await p.innerText('#trace')).includes('SMPL 2!C28'));
    assert((await p.innerText('#trace')).includes('排除 · 外推'));
    await shot('trace');await p.keyboard.press('Escape');
    await p.click('#provenance');assert((await p.innerText('#origin')).includes('10.17632/b2g644nf5z.1'));await p.keyboard.press('Escape');
    await p.selectOption('#filter','excluded');
    assert.equal(await p.locator('#rows tr').count(),1);
    assert((await p.innerText('#rows')).includes('S2+3'));
    assert.equal(await p.locator('#calibration circle').count(),18);
    await p.locator('#residuals circle').last().press('Enter');
    assert((await p.innerText('#trace .now')).includes('Raw S2!B18'));await p.keyboard.press('Escape');
    await p.click('#report');
    await p.frameLocator('#preview').locator('#groups').waitFor();
    assert.equal(await p.frameLocator('#preview').locator('svg').count(),2);
    await p.click('#paper .close');
    console.log('PASS provenance, exact source cell, exclusion detail, residual point, paper preview and UI-only filters');
    for(const [name,b] of Object.entries(batches)) {
      if(name==='hg_s2'){} // compare all rows with an active UI filter
      else if(name==='hg_s2_wls'||name==='hg_s1_wls')await p.click('[data-model=wls]');
      else await p.locator('.entry').filter({hasText:b.title}).click();
      await wait(b.curve);
      if(name==='hg_s2_wls'){
        assert((await p.innerText('#rows')).includes('4.95708'));
        await p.click('#standards');
        assert((await p.innerText('#trace')).includes('权重 100048'));
        await p.keyboard.press('Escape');await shot('weighted');
      }
      if(name==='aitc_log'){
        await p.click('#standards');
        assert.equal(await p.locator('#trace .source').count(),21);
        assert((await p.innerText('#trace')).includes('2766.252426470591'));
        await p.keyboard.press('Escape');
      }
      if(name==='pb570')assert(await p.locator('#samples').isHidden());
      await p.click('#validate');
      await p.waitForFunction(()=>!document.querySelector('#save-validation').disabled);
      if (name==='hg_s2'){
        assert((await p.innerText('.scores')).includes('0.18796'));
        assert((await p.innerText('.scores')).includes('0.258779'));
        assert.equal(await p.locator('.fold-table tbody tr').count(),6);
        await shot('holdout');
      }
      if(name==='edge_wls')assert((await p.innerText('#validation-result')).includes('未给出综合误差'));
      const downloadCV=await download('#save-validation',name+' validation');
      assert(downloadCV.equals(expected(Buffer.from(b.source),b,'validation')));
      await p.keyboard.press('Escape');
      await compare(Buffer.from(b.source),b);
      console.log('MATCH',name,'HTML CSV JSON + validation vs Wasm CLI');
    }
    const options={curve:'C1',model:'ols',xu:'',yu:'',note:'',limit:'10',minimum:'2'};
    const head='kind,id,concentration,response\n';
    const table=head+'standard,S0,0,1\nstandard,S1,1,3\nstandard,S2,2,5\n';
    const bytes=Buffer.from('\ufeff'+(table+'sample,"=1+2",,3\nsample,"<img src=x onerror=alert(1)>",,2\nsample,"多\n行",,5.00000000000000001\n').replaceAll('\n','\r\n'));
    const file=(name,buffer)=>({name,mimeType:'text/csv',buffer});
    await p.setInputFiles('#file',[file('未知,甲.csv',bytes),file('invalid.csv',Buffer.from(head+'bad,row'))]);
    await wait('C1');
    await p.fill('#find','=1+2');assert.equal(await p.locator('#rows tr').count(),1);
    await p.fill('#find','');
    assert.equal(await p.locator('#rows img').count(),0);
    assert.equal(await p.locator('#rows tr').count(),3);
    await compare(bytes,options);
    await p.selectOption('#batch-filter','error');
    assert.equal(await p.locator('.entry').count(),1);
    await p.locator('.entry').click();await p.locator('#fix').waitFor();
    assert(await p.isDisabled('#export'));assert((await p.innerText('#state')).includes('第 2 行'));
    await p.click('#fix');
    assert.equal(await p.locator('#text').evaluate(el=>el.value.substring(el.selectionStart,el.selectionEnd)),'bad,row');
    await p.fill('#text',table+'sample,Q,,3\nsample,Q,,3.1\n');
    await p.click('#apply');await wait('C1');
    await p.selectOption('#batch-filter','user');
    assert.equal(await p.locator('.entry').count(),2);
    await p.click('#open-settings');await p.fill('#curve','Review 7');
    await p.fill('#limit','1.0000000000000000001');await p.click('#run');
    await p.waitForFunction(()=>document.getElementById('reason').textContent.includes('precision'));
    assert(await p.isDisabled('#export'));
    await p.click('#open-settings');await p.fill('#limit','1');await p.click('#run');await wait('Review 7');
    await p.selectOption('#filter','high');assert.equal(await p.locator('#rows tr').count(),1);
    console.log('PASS multi-file import, BOM, CRLF, malicious ID, quoted line break, error isolation, repair and threshold edit');
    const weighted=batches.edge_wls.source;
    await p.click('#paste');await p.selectOption('#input-model','wls');await p.fill('#text',weighted);await p.click('#apply');
    await wait('C1');await compare(Buffer.from(weighted),{...options,model:'wls'});
    await p.setInputFiles('#file',file('bad.csv',Buffer.concat([Buffer.from(head),Buffer.of(255)])));
    await p.waitForFunction(()=>document.querySelector('#reason').textContent.includes('UTF-8'));
    assert(await p.isDisabled('#report'));assert(await p.isDisabled('#edit'));
    await p.setInputFiles('#file',file('limit.csv',Buffer.alloc(1048577)));
    await p.locator('#toast').waitFor();assert((await p.innerText('#toast')).includes('1 MiB'));
    await p.setInputFiles('#file',file('large.csv',Buffer.from(table+'sample,Z,,3\n'.repeat(5000))));
    await p.waitForFunction(()=>document.querySelector('#reason').textContent.includes('5000'));
    assert(await p.isDisabled('#export'));
    await p.selectOption('#batch-filter','real');
    // Two selections in one task. A stale computation must not re-enable export.
    await p.evaluate(()=>{const links=[...document.querySelectorAll('.entry')];links[1].click();links.find(el=>el.textContent.includes('Pb')).click();});
    await wait('Dai570');assert((await p.innerText('#title')).includes('Pb'));
    p.once('dialog',d=>d.accept());await p.click('#clear');await wait('Hg-S2-OLS');
    await p.selectOption('#batch-filter','user');assert.equal(await p.locator('.entry').count(),0);
    await p.selectOption('#batch-filter','all');
    console.log('PASS weighted paste, malformed UTF-8, browser limits, stale job cancellation and clearing');
    for(const width of [1280,1024,768,390,320]){
      await p.setViewportSize({width,height:850});
      const overflow=await p.evaluate(()=>document.documentElement.scrollWidth-window.innerWidth);
      assert(overflow<=0,'unexpected horizontal overflow at '+width+': '+overflow);
      if(width===390){
        await shot('mobile');await p.click('#menu');await p.fill('#find-batch','荧光');
        assert.equal(await p.locator('.entry').count(),1);
        await p.locator('.entry').click();await wait('FL-01-CAL');
        assert(await p.locator('#library').isHidden());
      }
    }
    await p.reload();await wait('Hg-S2-OLS');
    if (isHttp)assert.deepEqual(serverHits,['GET /LabBatch-QC/','GET /LabBatch-QC/']);
    assert.deepEqual(attempts,[]);assert.deepEqual(errors,[]);
    assert.equal(counter,Object.keys(batches).length*4+6);
    assert.equal(counter,46,'Review the download matrix if the bundled examples change');
    console.log('PASS 5 widths, mobile navigation, no unexpected HTTP, no page errors,',counter,'byte comparisons');
  } finally {
    if(browser)await browser.close();
    if(server.listening)server.close();
    fs.rmSync(tmp,{recursive:true,force:true});
  }
}
main().catch(e=>{console.error(e);process.exitCode=1;});
