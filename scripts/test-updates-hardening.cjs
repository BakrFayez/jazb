// Sabotage rig for the updater hardening (companion to scripts/test-updates.cjs, same local-feed method).
// A: cache directory deleted after the check, before the download -> the app must re-prepare it and finish.
// B: cache location blocked by a same-named file -> clear 'cache' error state, full OS error in updates.log,
//    manual-installer button visible; after unblocking, the same panel must recover to 'downloaded'.
const {_electron:electron}=require('playwright');
const fs=require('fs'),path=require('path'),os=require('os'),http=require('http'),crypto=require('crypto'),assert=require('assert');
const yaml=require('js-yaml');
const wait=ms=>new Promise(r=>setTimeout(r,ms));
const cacheDir=path.join(process.env.XDG_CACHE_HOME||path.join(os.homedir(),'.cache'),'jazb-update-test');
(async()=>{
 fs.mkdirSync('evidence/updates-hardening',{recursive:true});
 const payload=crypto.randomBytes(12*1024*1024);const requests=[];
 const server=http.createServer((req,res)=>{requests.push(req.url);if(req.url.split('?')[0]==='/latest.yml')return res.end(yaml.dump({version:'1.1.0',files:[{url:'Jazb-test.exe',size:payload.length,sha512:crypto.createHash('sha512').update(payload).digest('base64')}],path:'Jazb-test.exe',sha512:crypto.createHash('sha512').update(payload).digest('base64'),releaseNotes:'اختبار تصليب المحدّث.'}));if(req.url==='/Jazb-test.exe'){res.writeHead(200,{'Content-Length':payload.length});let offset=0;const timer=setInterval(()=>{const end=Math.min(offset+128*1024,payload.length);res.write(payload.subarray(offset,end));offset=end;if(offset===payload.length){clearInterval(timer);res.end();}},80);res.on('close',()=>clearInterval(timer));}else{res.writeHead(404);res.end();}});
 await new Promise(r=>server.listen(18766,'127.0.0.1',r));let app,logFile='';
 async function launch(profile){fs.rmSync(profile,{recursive:true,force:true});fs.mkdirSync(profile,{recursive:true});fs.rmSync(cacheDir,{recursive:true,force:true});app=await electron.launch({args:['.','--no-sandbox','--disable-gpu','--user-data-dir='+path.resolve(profile)],env:{...process.env,DISPLAY:':99',JAZB_UPDATE_TEST:'1',JAZB_UPDATE_FEED:'http://127.0.0.1:18766'}});const page=await app.firstWindow();await page.waitForSelector('h1');logFile=path.join(await app.evaluate(({app:a})=>a.getPath('userData')),'updates.log');return page;}
 async function state(page){return page.evaluate(()=>window.jazb.call('updateState'));}
 async function until(page,status){for(let i=0;i<300;i++){const s=await state(page);if(s.status===status)return s;await wait(100);}throw Error('Expected '+status+': '+JSON.stringify(await state(page)));}
 function logTail(since){try{return fs.readFileSync(logFile,'utf8').slice(since);}catch{return '';}}
 function logSize(){try{return fs.statSync(logFile).size;}catch{return 0;}}
 const results={rig:'Same synthetic 12 MiB fixture as scripts/test-updates.cjs; installer execution disabled in dev test.',cacheDir};
 try{
  // Baseline: plain check -> download -> ready, cache prepared by the app.
  let page=await launch('evidence/updates-hardening/profile-base');let mark=logSize();
  await until(page,'available');await page.locator('.update-banner').getByRole('button',{name:'تحديث الآن',exact:true}).click();
  results.baseline=await until(page,'downloaded');
  assert(fs.existsSync(path.join(cacheDir,'pending','Jazb-test.exe')),'downloaded file missing from pending cache');
  const baseLog=logTail(mark);assert(baseLog.includes('downloaded-sha512-verified 1.1.0'));assert(!baseLog.includes('download-failed'));
  results.baselineLog=baseLog.trim();await page.screenshot({path:'evidence/updates-hardening/01-baseline-downloaded.png'});await app.close();app=null;
  // Sabotage A: whole cache directory deleted after the check, right before the download.
  page=await launch('evidence/updates-hardening/profile-a');mark=logSize();
  await until(page,'available');fs.rmSync(cacheDir,{recursive:true,force:true});assert(!fs.existsSync(cacheDir));
  await page.locator('.update-banner').getByRole('button',{name:'تحديث الآن',exact:true}).click();
  results.sabotageA=await until(page,'downloaded');assert(fs.existsSync(path.join(cacheDir,'pending','Jazb-test.exe')),'cache was not re-prepared');
  results.sabotageALog=logTail(mark).trim();await page.screenshot({path:'evidence/updates-hardening/02-sabotage-a-downloaded.png'});await app.close();app=null;
  // Sabotage B: a regular file sits where the cache directory must be created.
  page=await launch('evidence/updates-hardening/profile-b');mark=logSize();
  await until(page,'available');fs.rmSync(cacheDir,{recursive:true,force:true});fs.writeFileSync(cacheDir,'blocked');
  await page.getByRole('button',{name:/الإعدادات/}).first().click();
  const panel=page.locator('.update-panel');await panel.getByRole('button',{name:'تحديث الآن',exact:true}).click();
  results.sabotageB=await until(page,'error');assert.equal(results.sabotageB.reason,'cache','expected reason=cache, got '+JSON.stringify(results.sabotageB));
  const bLog=logTail(mark);assert(/cache-prepare-failed/.test(bLog),'log lacks cache-prepare-failed: '+bLog);
  assert(/cache-prepare-failed (ENOTDIR|EEXIST): /.test(bLog),'log error is not full code + message: '+bLog);
  assert(!/download-failed/.test(bLog),'download was attempted despite failed preparation');
  results.sabotageBLog=bLog.trim();
  assert((await panel.locator('.update-status').innerText()).includes('تعذّر تجهيز مجلد تنزيل التحديث'));
  await panel.getByRole('button',{name:'تنزيل المثبّت يدويًا',exact:true}).waitFor({state:'visible'});
  results.sabotageBManualButton='visible';await page.screenshot({path:'evidence/updates-hardening/03-sabotage-b-error.png'});
  // Recovery: unblock and retry from the same panel.
  fs.unlinkSync(cacheDir);await panel.getByRole('button',{name:'تحديث الآن',exact:true}).click();
  results.sabotageBRecovery=await until(page,'downloaded');await page.screenshot({path:'evidence/updates-hardening/04-sabotage-b-recovered.png'});await app.close();app=null;
  results.requests=requests.length;
  fs.writeFileSync('evidence/updates-hardening/results.json',JSON.stringify(results,null,2));
  console.log('UPDATE HARDENING TEST PASS',JSON.stringify({baseline:results.baseline.status,sabotageA:results.sabotageA.status,sabotageB:results.sabotageB.status+'/'+results.sabotageB.reason,recovery:results.sabotageBRecovery.status,requests:requests.length}));
 }finally{if(app)await app.close();server.close();}
})().catch(e=>{console.error(e);process.exit(1)});
