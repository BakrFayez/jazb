import React,{useEffect,useState} from 'react';
import ar from './locales/ar.json';import en from './locales/en.json';
export function useUpdates(){const[state,set]=useState<any>({status:'idle',currentVersion:'1.0.4'});useEffect(()=>{window.jazb.call('updateState').then(set);return window.jazb.on('update-state',set);},[]);return state;}
export function UpdateUI({state,language,mode='banner'}:{state:any;language:string;mode?:string}){
 const strings:any=language==='en'?en:ar;const t=(key:string)=>strings['update_'+key];
 const [failure,setFailure]=useState('');const [owner,setOwner]=useState('');const[repo,setRepo]=useState('');
 useEffect(()=>{setOwner(state.config?.owner||'BakrFayez');setRepo(state.config?.repo||'jazb');},[state.config?.owner,state.config?.repo]);
 const call=(action:string,extra={})=>{setFailure('');window.jazb.call('update',{action,...extra}).catch(()=>setFailure(t('configError')));};
 const downloading=state.status==='downloading',ready=state.status==='downloaded',available=state.status==='available';
 if(mode==='title')return downloading?<span className="update-title">{t('downloading')} {Math.floor(state.percent)}%<i style={{width:state.percent+'%'}}/></span>:null;
 if(mode==='banner'&&(state.hidden||!['available','downloading','downloaded'].includes(state.status)))return null;
 return <section className={mode==='banner'?'update-banner':'settings-panel update-panel'} aria-label={t('title')} aria-live="polite">
 <div className="update-copy"><span className="eyebrow">JAZB / {t('title')}</span><h3>{ready?t('ready'):downloading?t('downloading'):available?t('available')+' '+state.version:t('title')}</h3>
 {available&&<p className="update-notes" dir="auto">{state.notes||t('notes')}</p>}
 {downloading&&<><div className="progress"><div style={{width:state.percent+'%'}}/></div><p className="update-percent" dir="ltr">{Math.floor(state.percent)}% · {(state.transferred/1048576||0).toFixed(1)} / {(state.total/1048576||0).toFixed(1)} MB</p></>}
 {mode!=='banner'&&<p className="update-status">{state.status==='current'?t('current')+' '+state.currentVersion:state.status==='checking'?t('checking'):state.status==='error'?(state.reason==='cache'?t('cacheError'):state.reason==='damaged'?t('damaged'):state.version?t('downloadError'):t('offline')):t('version')+' '+state.currentVersion}</p>}
 </div><div className="update-actions">{(available||(state.status==='error'&&state.version))&&<button className="update-primary" onClick={()=>call('download')}>{t('now')}</button>}{state.status==='error'&&state.version&&<button onClick={()=>call('manual')}>{t('manual')}</button>}{ready&&<button className="update-primary" onClick={()=>call('install')}>{t('restart')}</button>}{mode==='banner'&&!downloading&&<button onClick={()=>call('later')}>{t('later')}</button>}{mode!=='banner'&&<button disabled={['checking','downloading','downloaded'].includes(state.status)} onClick={()=>call('check')}>{t('check')}</button>}</div>
 {mode==='settings'&&<><p className="update-privacy">{t('privacy')}</p><details><summary>{t('advanced')}</summary><form onSubmit={e=>{e.preventDefault();call('config',{owner,repo});}}><label>GitHub owner<input dir="ltr" required pattern="[-A-Za-z0-9_.]+" value={owner} onChange={e=>setOwner(e.target.value)}/></label><label>GitHub repository<input dir="ltr" required pattern="[-A-Za-z0-9_.]+" value={repo} onChange={e=>setRepo(e.target.value)}/></label><button disabled={['checking','available','downloading','downloaded'].includes(state.status)}>{t('save')}</button></form>{failure&&<p role="alert">{failure}</p>}<button onClick={()=>call('log')}>{t('log')}</button></details></>}
 </section>;
}
