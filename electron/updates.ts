import {app,BrowserWindow,dialog,shell} from 'electron';
import {AppImageUpdater,MacUpdater,NsisUpdater} from 'electron-updater';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';

export function createUpdates(window:()=>BrowserWindow, active:()=>boolean, beforeInstall:()=>void, english:()=>boolean){
  const test=!app.isPackaged&&process.env.JAZB_UPDATE_TEST==='1';
  const configPath=path.join(app.getAppPath(),'update.config.json');
  const overridePath=path.join(app.getPath('userData'),'update.config.json');
  const logPath=path.join(app.getPath('userData'),'updates.log');
  let config={owner:'BakrFayez',repo:'jazb'};
  for(const file of [configPath,overridePath])try{config=validate(JSON.parse(fs.readFileSync(file,'utf8')));}catch{}
  // Test mode always exercises the NSIS path the local rig documents, on any host OS.
  const updater=test?new NsisUpdater():process.platform==='darwin'?new MacUpdater():process.platform==='linux'?new AppImageUpdater():new NsisUpdater();
  // Override the library's generated staging identifier with an empty header.
  updater.requestHeaders={'x-user-staging-id':''};
  updater.autoDownload=false;
  updater.autoInstallOnAppQuit=false;
  updater.allowPrerelease=false;
  updater.allowDowngrade=false;
  updater.disableWebInstaller=true;
  // Full downloads only: no blockmap reconstruction, no dependence on a cached installer.
  updater.disableDifferentialDownload=true;
  // No publisherName is shipped: SHA-512 remains mandatory in electron-updater.
  if(test){(updater as any)._testOnlyOptions={platform:'win32',isUseDifferentialDownload:false};updater.forceDevUpdateConfig=true;updater.updateConfigPath=path.join(app.getAppPath(),'dev-app-update.yml');}
  updater.logger={info:()=>{},warn:()=>{},error:()=>{},debug:()=>{}};
  let state:any={status:'idle',currentVersion:app.getVersion(),percent:0,hidden:false,config};
  let busy=false;
  function log(event:string,detail=''){try{if(fs.existsSync(logPath)&&fs.statSync(logPath).size>512000)fs.renameSync(logPath,logPath+'.old');fs.appendFileSync(logPath,`${new Date().toISOString()} ${event} ${detail.slice(0,240)}\n`);}catch{}}
  function emit(patch:any){state={...state,...patch};const w=window();if(w&&!w.isDestroyed()){w.webContents.send('update-state',state);w.setProgressBar(state.status==='downloading'?state.percent/100:-1);}}
  // Full OS error text (code + message), never a bare code: field failures must diagnose themselves from the log alone.
  function describeError(e:any){const code=String(e?.code||e?.name||'');const message=String(e?.message||e||'').replace(/\s+/g,' ').trim();return message&&code&&!message.startsWith(code)?code+': '+message:message||code||'update-failed';}
  // Same file electron-updater reads on the download path (ElectronAppAdapter.appUpdateConfigPath).
  function updateConfigFile(){return app.isPackaged?path.join(process.resourcesPath,'app-update.yml'):path.join(app.getAppPath(),'dev-app-update.yml');}
  // Same directory electron-updater downloads into: baseCachePath + updaterCacheDirName (AppUpdater.getOrCreateDownloadHelper).
  function cacheDir(){let base='';if(process.platform==='win32')base=process.env.LOCALAPPDATA||path.join(os.homedir(),'AppData','Local');else if(process.platform==='darwin')base=path.join(os.homedir(),'Library','Caches');else base=process.env.XDG_CACHE_HOME||path.join(os.homedir(),'.cache');let name=app.getName();try{const match=fs.readFileSync(updateConfigFile(),'utf8').match(/updaterCacheDirName:\s*['"]?([^\s'"]+)/);if(match)name=match[1];}catch{}return path.join(base,name);}
  // Create the cache + pending folders and prove writability before the library is asked to download.
  function prepareCache():{reason?:string,error?:any}{try{fs.readFileSync(updateConfigFile(),'utf8');}catch(e){return {reason:'damaged',error:e};}try{const pending=path.join(cacheDir(),'pending');fs.mkdirSync(pending,{recursive:true});const probe=path.join(pending,'.write-probe');fs.writeFileSync(probe,'jazb');fs.unlinkSync(probe);}catch(e){return {reason:'cache',error:e};}return {};}
  function resetCache(){try{fs.rmSync(path.join(cacheDir(),'pending'),{recursive:true,force:true});}catch{}return prepareCache();}
  function feed(){updater.setFeedURL(test?{provider:'generic',url:process.env.JAZB_UPDATE_FEED!}:{provider:'github',...config,private:false});}
  feed();
  updater.on('checking-for-update',()=>emit({status:'checking'}));
  updater.on('update-not-available',()=>{log('current');emit({status:'current',hidden:false});});
  updater.on('update-available',info=>{const raw=Array.isArray(info.releaseNotes)?info.releaseNotes.map(n=>n.note).join(' '):String(info.releaseNotes||'');log('available',info.version);emit({status:'available',version:info.version,notes:raw.replace(/<[^>]*>/g,' ').replace(/\s+/g,' ').slice(0,360),hidden:false});});
  updater.on('download-progress',p=>emit({status:'downloading',percent:p.percent,transferred:p.transferred,total:p.total}));
  updater.on('update-downloaded',info=>{log('downloaded-sha512-verified',info.version);emit({status:'downloaded',percent:100,hidden:false});});
  let inDownload=false;
  updater.on('error',(e:any)=>{log('error',describeError(e));if(!inDownload)emit({status:'error',reason:''});});
  async function check(){if(busy||['downloading','downloaded'].includes(state.status))return state;if(!app.isPackaged&&!test){emit({status:'development'});return state;}busy=true;try{await updater.checkForUpdates();}catch(e){log('check-failed',describeError(e));}finally{busy=false;}return state;}
  function validate(v:any){if(!v||!/^[-\w.]{1,100}$/.test(v.owner)||!/^[-\w.]{1,100}$/.test(v.repo))throw Error('Invalid GitHub owner/repo');return {owner:v.owner,repo:v.repo};}
  async function command(a:any){switch(a?.action){case 'check':return check();case 'download':if(busy||!['available','error'].includes(state.status)||!state.version)return state;busy=true;inDownload=true;emit({status:'downloading',percent:0,hidden:false,reason:''});
      try{let prep=prepareCache();if(prep.reason){log('cache-prepare-failed',describeError(prep.error));emit({status:'error',reason:prep.reason});break;}
      try{await updater.downloadUpdate();}catch(first){log('download-failed',describeError(first));prep=resetCache();if(prep.reason){log('cache-prepare-failed',describeError(prep.error));emit({status:'error',reason:prep.reason});break;}log('download-retry',state.version);emit({status:'downloading',percent:0,hidden:false});await updater.downloadUpdate();}}
      catch(e){log('download-failed',describeError(e));emit({status:'error',reason:'download'});}
      finally{busy=false;inDownload=false;}break;
    case 'manual':if(state.version&&!test){try{await shell.openExternal(`https://github.com/${config.owner}/${config.repo}/releases/tag/v${state.version}`);}catch{}}break;
    case 'later':emit({hidden:true});break;
    case 'show':emit({hidden:false});break;
    case 'install':if(state.status!=='downloaded'||test)return false;if(active()){const en=english();const choice=await dialog.showMessageBox(window(),{type:'question',message:en?'Downloads are active. Restart and install?':'هناك تحميل نشط. هل تريد إعادة التشغيل والتثبيت؟',detail:en?'Unfinished downloads will be restored paused.':'ستُستعاد التحميلات غير المكتملة بحالة الإيقاف المؤقت.',buttons:en?['Later','Restart and install']:['لاحقًا','إعادة التشغيل والتثبيت'],defaultId:0,cancelId:0});if(choice.response!==1)return false;}beforeInstall();updater.quitAndInstall(false,true);break;
    case 'config':if(busy||['available','downloading','downloaded'].includes(state.status))throw Error('Finish or restart before changing update source');config=validate(a);fs.writeFileSync(overridePath,JSON.stringify(config,null,2));feed();emit({config,status:'idle'});break;
    case 'log':if(!fs.existsSync(logPath))log('opened');shell.showItemInFolder(logPath);break;
  }return state;}
  const timer=setInterval(()=>void check(),6*60*60*1000);timer.unref();
  return {command,snapshot:()=>state,start:()=>void check()};
}
