import {BrowserWindow,WebContentsView,session,Session} from 'electron';
import fs from 'node:fs';
import path from 'node:path';

export interface BrowserDeps{
  window:()=>BrowserWindow|undefined;
  send:(payload:any)=>void;
  addJob:(spec:any)=>Promise<string>;
  userData:()=>string;
  fallbackUA:string;
}

interface Candidate{
  id:string;url:string;type:'hls'|'dash'|'file';host:string;label:string;
  duration:number|null;height:number|null;size:number|null;sizeApprox:boolean;
  drm:boolean;short:boolean;ad:boolean;playerUsed:boolean;media:boolean;
  score:number;isMain:boolean;status:string;ext:string;seenAt:number;
}

const MEDIA_EXTS=['mp4','webm','mkv','mov','avi','mp3','m4a','wav','flac','ogg','opus'];
const SEGMENT_EXTS=['ts','m4s','cmfv','cmfa'];
const AD_PATTERN=/doubleclick|googlesyndication|adservice|amazon-adsystem|moatads|scorecardresearch|\/ads?\b|[-_/]ads?[-_/]|preroll|midroll|vast|adnxs|adsrvr|innovid/i;

function extOf(u:URL){const m=u.pathname.toLowerCase().match(/\.([a-z0-9]{2,5})$/);return m?m[1]:'';}
function dirKey(u:URL){return u.origin+u.pathname.slice(0,u.pathname.lastIndexOf('/')+1);}
function isSegment(u:URL,range:boolean){
  const ext=extOf(u);
  if(SEGMENT_EXTS.includes(ext))return true;
  if(/seg(ment)?[-_/]|[-_/]seg\d|chunk[-_/]|frag(ment)?[-_/]|[-_/]part[-_/]/i.test(u.pathname))return true;
  if(range&&/(^|\.)googlevideo\.com$/.test(u.hostname))return true;
  return false;
}
function parseIsoDuration(v:string|null):number|null{
  if(!v)return null;const m=v.match(/PT(?:(\d+(?:\.\d+)?)H)?(?:(\d+(?:\.\d+)?)M)?(?:(\d+(?:\.\d+)?)S)?/);
  if(!m)return null;return Math.round((Number(m[1]||0)*3600+Number(m[2]||0)*60+Number(m[3]||0))*10)/10;
}

function cleanUA(){const cv=process.versions.chrome||'140.0.0.0';const plat=process.platform==='win32'?'Windows NT 10.0; Win64; x64':process.platform==='darwin'?'Macintosh; Intel Mac OS X 10_15_7':'X11; Linux x86_64';return 'Mozilla/5.0 ('+plat+') AppleWebKit/537.36 (KHTML, like Gecko) Chrome/'+cv+' Safari/537.36';}
export function createBrowser(deps:BrowserDeps){
  let ses:Session|null=null;
  let view:WebContentsView|null=null;
  let open=false;
  let bounds:{x:number,y:number,width:number,height:number}|null=null;
  let boundsVisible=false;
  let suspended=false;
  let pageUrl='';
  let pageTitle='';
  let loading=false;
  const candidates=new Map<string,Candidate>();
  const rangeById=new Map<number,boolean>();
  const enrichQueue:string[]=[];
  let enrichActive=0;
  let emitTimer:ReturnType<typeof setTimeout>|null=null;
  let seq=0;
  // Conservative built-in ad/tracker blocklist — curated domains only, no external list
  // downloads. Matches the domain and its subdomains; media CDNs and player hosts are
  // never on it, so legitimate playback traffic is untouched.
  const AD_HOSTS=['doubleclick.net','googlesyndication.com','googleadservices.com','adservice.google.com','google-analytics.com','ads.yahoo.com','amazon-adsystem.com','taboola.com','outbrain.com','criteo.com','criteo.net','adsrvr.org','adnxs.com','rubiconproject.com','pubmatic.com','smartadserver.com','adform.net','moatads.com','scorecardresearch.com','popads.net','popcash.net','propellerads.com','adcash.com','clickadu.com','exoclick.com','juicyads.com','trafficjunky.com','mgid.com','revcontent.com','adsterra.com','hilltopads.net','bidvertiser.com'];
  const isAdHost=(host:string)=>{const h=(host||'').toLowerCase();return AD_HOSTS.some(d=>h===d||h.endsWith('.'+d));};
  let blockedAds=0;

  function snapshot(){
    const list=[...candidates.values()].sort((a,b)=>b.score-a.score||a.seenAt-b.seenAt).slice(0,12);
    list.forEach((c,i)=>{c.isMain=i===0;});
    const wc=view?.webContents;
    return {open,url:pageUrl,title:pageTitle,loading,blockedAds,
      canBack:!!wc&&wc.navigationHistory.canGoBack(),
      canForward:!!wc&&wc.navigationHistory.canGoForward(),
      candidates:list.map(c=>({...c}))};
  }
  function emit(){if(emitTimer)return;emitTimer=setTimeout(()=>{emitTimer=null;deps.send(snapshot());},200);}
  function emitNow(){if(emitTimer){clearTimeout(emitTimer);emitTimer=null;}deps.send(snapshot());}

  function score(c:Candidate){
    let s=0;
    if(c.playerUsed)s+=50;
    if(c.type!=='file')s+=30;
    if(c.duration)s+=Math.min(c.duration,3600)/60;
    if(c.height&&c.height>=720)s+=15;else if(c.height&&c.height>=480)s+=10;
    if(c.media)s+=25;
    if(c.ad)s-=40;
    if(c.duration&&c.duration<20)s-=25;
    if(c.type==='file'&&c.size&&c.size<1048576)s-=20;
    c.score=Math.round(s*10)/10;
    c.short=!!c.duration&&c.duration<20;
  }

  async function sessionFetch(url:string,referer:string,method='GET'):Promise<{ok:boolean,status:number,text:()=>Promise<string>,headers:Headers,url:string}>{
    const cookies=ses?await ses.cookies.get({url}):[];
    const header=cookies.map(c=>c.name+'='+c.value).join('; ');
    const ua=view?.webContents.getUserAgent()||deps.fallbackUA;
    const response=await fetch(url,{method,redirect:'follow',signal:AbortSignal.timeout(15000),
      headers:{'User-Agent':ua,...(referer?{Referer:referer}:{}) ,...(header?{Cookie:header}:{})}});
    return {ok:response.ok,status:response.status,text:async()=>{const t=await response.text();return t.slice(0,2*1024*1024);},headers:response.headers,url:response.url};
  }

  async function enrich(c:Candidate){
    try{
      if(c.type==='hls'){
        const r=await sessionFetch(c.url,pageUrl);
        if(r.ok){
          const text=await r.text();
          if(/EXT-X-KEY:[^\n]*METHOD=(?!NONE)[^\n]*/i.test(text)&&/METHOD=SAMPLE-AES|skd:\/\/|widevine|playready|fairplay/i.test(text))c.drm=true;
          const master=/#EXT-X-STREAM-INF/.test(text);
          let variants:{height:number,bandwidth:number,url:string}[]=[];
          if(master){
            for(const m of text.matchAll(/#EXT-X-STREAM-INF:([^\n]+)\n([^#\n][^\n]*)/g)){
              const attrs=m[1];const height=Number(attrs.match(/RESOLUTION=\d+x(\d+)/)?.[1]||0);
              const bandwidth=Number(attrs.match(/BANDWIDTH=(\d+)/)?.[1]||0);
              variants.push({height,bandwidth,url:new URL(m[2].trim(),r.url).href});
            }
            variants.sort((a,b)=>b.bandwidth-a.bandwidth);
            if(variants.length)c.height=variants[0].height||null;
            const best=variants[0];
            if(best){try{const vr=await sessionFetch(best.url,pageUrl);if(vr.ok){const vt=await vr.text();
              if(/EXT-X-KEY:[^\n]*METHOD=(?!NONE)[^\n]*/i.test(vt)&&/METHOD=SAMPLE-AES|skd:\/\/|widevine|playready|fairplay/i.test(vt))c.drm=true;
              const total=[...vt.matchAll(/#EXTINF:([\d.]+)/g)].reduce((n,m)=>n+Number(m[1]),0);
              if(total>0)c.duration=Math.round(total*10)/10;
              if(best.bandwidth&&c.duration)c.size=Math.round(best.bandwidth*c.duration/8),c.sizeApprox=true;
            }}catch{}}
          }else{
            const total=[...text.matchAll(/#EXTINF:([\d.]+)/g)].reduce((n,m)=>n+Number(m[1]),0);
            if(total>0)c.duration=Math.round(total*10)/10;
          }
        }
      }else if(c.type==='dash'){
        const r=await sessionFetch(c.url,pageUrl);
        if(r.ok){
          const text=await r.text();
          if(/<ContentProtection/i.test(text))c.drm=true;
          c.duration=parseIsoDuration(text.match(/mediaPresentationDuration="([^"]+)"/)?.[1]||null)
            ??parseIsoDuration(text.match(/<Period[^>]*duration="([^"]+)"/)?.[1]||null);
          const heights=[...text.matchAll(/<Representation[^>]*height="(\d+)"/g)].map(m=>Number(m[1]));
          if(heights.length)c.height=Math.max(...heights);
        }
      }else{
        try{
          const r=await sessionFetch(c.url,pageUrl,'HEAD');
          const len=Number(r.headers.get('content-length'));
          if(len>0)c.size=len;
          if(!c.size){const g=await sessionFetch(c.url,pageUrl);const gl=Number(g.headers.get('content-length'));if(gl>0)c.size=gl;}
        }catch{}
      }
    }catch{}
    c.status='ready';
    score(c);
    emit();
  }
  function queueEnrich(key:string){
    enrichQueue.push(key);
    const pump=()=>{while(enrichActive<3&&enrichQueue.length){const id=enrichQueue.shift()!;const cand=candidates.get(id);if(!cand)continue;enrichActive++;enrich(cand).finally(()=>{enrichActive--;pump();});}};
    pump();
  }

  function markPlayerUsed(segmentUrl:string){
    let su:URL;try{su=new URL(segmentUrl);}catch{return;}
    const key=dirKey(su);
    for(const c of candidates.values()){
      if(c.type==='file')continue;
      let cu:URL;try{cu=new URL(c.url);}catch{continue;}
      if(dirKey(cu)===key&&!c.playerUsed){c.playerUsed=true;score(c);emit();}
    }
  }

  function inspect(details:any){
    const rawUrl=String(details.url||'');
    if(!/^https?:\/\//i.test(rawUrl))return;
    let u:URL;try{u=new URL(rawUrl);}catch{return;}
    const headers:Record<string,string>={};
    for(const [k,v] of Object.entries(details.responseHeaders||{}))headers[k.toLowerCase()]=Array.isArray(v)?v[0]:String(v);
    const type=(headers['content-type']||'').split(';')[0].trim().toLowerCase();
    const ext=extOf(u);
    const range=rangeById.get(details.id)===true;
    if(isSegment(u,range)){markPlayerUsed(rawUrl);return;}
    const isHls=ext==='m3u8'||type==='application/vnd.apple.mpegurl'||type==='application/x-mpegurl'||type==='audio/mpegurl'||type==='audio/x-mpegurl';
    const isDash=ext==='mpd'||type==='application/dash+xml';
    const isMedia=MEDIA_EXTS.includes(ext)||type.startsWith('video/')||(type.startsWith('audio/')&&!isHls);
    if(!isHls&&!isDash&&!isMedia)return;
    if(details.statusCode&&details.statusCode>=400)return;
    const size=Number(headers['content-length']||0)||null;
    if(isMedia&&!isHls&&!isDash&&size&&size<32768)return;
    const kind:'hls'|'dash'|'file'=isHls?'hls':isDash?'dash':'file';
    const key=kind==='file'?rawUrl:u.origin+u.pathname;
    const existing=candidates.get(key);
    if(existing){if(kind!=='file')existing.url=rawUrl;return;}
    const c:Candidate={id:'c'+(++seq),url:rawUrl,type:kind,host:u.hostname,
      label:decodeURIComponent(u.pathname.split('/').filter(Boolean).at(-1)||u.hostname).slice(0,120),
      // For manifests (HLS/DASH) the response content-length is the playlist file's own
      // length, not the media size — seeding it produced false sizes (often "0 KB").
      // Manifest candidates start with no size; enrich() fills an estimate only when
      // bandwidth and duration are both known, otherwise the row shows duration alone.
      duration:null,height:null,size:kind==='file'?size:null,sizeApprox:false,
      drm:false,short:false,ad:AD_PATTERN.test(rawUrl),playerUsed:false,
      media:details.resourceType==='media',score:0,isMain:false,status:'probing',ext,seenAt:Date.now()};
    score(c);
    candidates.set(key,c);
    emit();
    queueEnrich(key);
  }

  function ensureSession(){
    if(ses)return ses;
    ses=session.fromPartition('persist:jazb-browser',{cache:true});
    ses.setPermissionRequestHandler((_wc,_perm,cb)=>cb(false));
    // Ad/tracker requests are cancelled before they leave the machine — this also covers
    // main-frame redirect hijacks to ad domains, and keeps ad junk out of the capture.
    ses.webRequest.onBeforeRequest({urls:['*://*/*']},(details,cb)=>{
      let block=false;
      try{block=isAdHost(new URL(details.url).hostname);}catch{}
      if(block){blockedAds++;emit();}
      cb({cancel:block});
    });
    ses.webRequest.onBeforeSendHeaders({urls:['*://*/*']},(details,cb)=>{
      const h=details.requestHeaders||{};
      rangeById.set(details.id,!!(h.Range||h.range));
      if(rangeById.size>4000)rangeById.clear();
      cb({requestHeaders:h});
    });
    ses.webRequest.onHeadersReceived({urls:['*://*/*']},(details,cb)=>{try{inspect(details);}catch{}cb({});});
    ses.webRequest.onCompleted({urls:['*://*/*']},details=>{rangeById.delete(details.id);});
    ses.webRequest.onErrorOccurred({urls:['*://*/*']},details=>{rangeById.delete(details.id);});
    return ses;
  }

  function applyBounds(){
    if(!view)return;
    if(open&&bounds&&boundsVisible&&!suspended){view.setBounds({x:Math.round(bounds.x),y:Math.round(bounds.y),width:Math.round(bounds.width),height:Math.round(bounds.height)});view.setVisible(true);}
    else view.setVisible(false);
  }

  function ensureView(){
    ensureSession();
    if(view)return view;
    view=new WebContentsView({webPreferences:{session:ses!,contextIsolation:true,nodeIntegration:false,sandbox:true}});
    view.setBackgroundColor('#0B0F14');
    const wc=view.webContents;
    // Popups and new-window attempts are always denied — no ad windows, ever.
    wc.setWindowOpenHandler(()=>{blockedAds++;emit();return {action:'deny'};});
    try{wc.setUserAgent(cleanUA());}catch{}
    wc.on('will-navigate',(e,url)=>{let ad=false;try{ad=isAdHost(new URL(url).hostname);}catch{}if(ad||(!/^https?:\/\//i.test(url)&&url!=='about:blank'))e.preventDefault();});
    wc.on('did-navigate',(_e,url)=>{pageUrl=url;candidates.clear();blockedAds=0;emitNow();});
    wc.on('did-start-loading',()=>{loading=true;emit();});
    wc.on('did-stop-loading',()=>{loading=false;emitNow();});
    wc.on('page-title-updated',(_e,title)=>{pageTitle=title;emit();});
    wc.on('did-fail-load',()=>{loading=false;emitNow();});
    return view;
  }

  function openBrowser(url?:string){
    const v=ensureView();const w=deps.window();if(!w||w.isDestroyed())return;
    if(!open){w.contentView.addChildView(v);open=true;}
    applyBounds();
    if(url)navigateTo(url);
    else if(!v.webContents.getURL())v.webContents.loadURL('about:blank').catch(()=>{});
    emitNow();
  }
  function navigateTo(raw:string){
    const v=ensureView();const text=String(raw||'').trim();if(!text)return;
    let u:URL|null=null;
    try{u=new URL(text);}catch{try{u=new URL('https://'+text);}catch{u=null;}}
    if(!u||!['http:','https:'].includes(u.protocol))return;
    if(!open)openBrowser();
    v.webContents.loadURL(u.href).catch(()=>{});
  }

  return {
    snapshot,
    open:(url?:string)=>openBrowser(url),
    close(){
      const w=deps.window();
      if(view&&w&&!w.isDestroyed()&&open){try{w.contentView.removeChildView(view);}catch{}}
      open=false;emitNow();
    },
    setSuspended(v:boolean){suspended=v;applyBounds();},
    navigate:(raw:string)=>navigateTo(raw),
    control(action:string){
      if(!view)return;const wc=view.webContents;
      if(action==='back'&&wc.navigationHistory.canGoBack())wc.navigationHistory.goBack();
      if(action==='forward'&&wc.navigationHistory.canGoForward())wc.navigationHistory.goForward();
      if(action==='reload')wc.reload();
      if(action==='stop')wc.stop();
      emitNow();
    },
    setBounds(rect:any){
      if(!rect||rect.visible===false||!(rect.width>0)||!(rect.height>0)){boundsVisible=false;applyBounds();return;}
      bounds={x:rect.x,y:rect.y,width:rect.width,height:rect.height};boundsVisible=true;applyBounds();
    },
    async download(candidateId:string,opts:any){
      const c=[...candidates.values()].find(x=>x.id===candidateId);
      if(!c)throw Error('Candidate not found');
      if(c.drm)throw Error('DRM');
      const all=ses?await ses.cookies.get({}):[];
      const hosts=[pageUrl,c.url].map(u=>{try{return new URL(u).hostname;}catch{return ''}}).filter(Boolean);
      const match=(cookie:any)=>{const d=String(cookie.domain||'').replace(/^\./,'');return hosts.some(h=>h===d||h.endsWith('.'+d));};
      const lines=all.filter(match).map(ck=>[String(ck.domain||''),String(ck.domain||'').startsWith('.')?'TRUE':'FALSE',ck.path||'/',ck.secure?'TRUE':'FALSE',String(Math.floor(ck.expirationDate||0)),ck.name,ck.value].join('\t'));
      let cookiesFile='';
      if(lines.length){
        cookiesFile=path.join(deps.userData(),'browser-cookies-'+Date.now().toString(36)+Math.random().toString(36).slice(2,8)+'.txt');
        fs.writeFileSync(cookiesFile,'# Netscape HTTP Cookie File\n'+lines.join('\n')+'\n');
      }
      let poster='';try{const raw=await view?.webContents.executeJavaScript("(()=>{try{var m=document.querySelector('meta[property=\"og:image\"]');var v=document.querySelector('video');return (m&&m.content)||(v&&v.poster)||'';}catch(e){return '';}})()",true);if(typeof raw==='string'&&raw){const u=new URL(raw,pageUrl||c.url).href;if(u.startsWith('https:'))poster=u;}}catch{}
      const spec={url:c.url,thumbnail:poster,title:(pageTitle||c.label).slice(0,500),host:c.host,duration:c.duration||0,
        audioQuality:[0,128,192,256,320].includes(opts?.audioQuality)?opts.audioQuality:192,
        format:['MP4','MKV','WEBM','MP3','M4A','WAV','FLAC'].includes(opts?.format)?opts.format:'MP4',
        quality:['best','4320','2160','1440','1080','720','480','360'].includes(String(opts?.quality))?String(opts.quality):'best',
        referer:pageUrl||c.url,userAgent:view?.webContents.getUserAgent()||deps.fallbackUA,cookiesFile};
      try{return await deps.addJob(spec);}
      catch(e){if(cookiesFile){try{fs.rmSync(cookiesFile,{force:true});}catch{}}throw e;}
    },
  };
}
