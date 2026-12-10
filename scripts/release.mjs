import fs from 'node:fs';
import path from 'node:path';
import {spawnSync} from 'node:child_process';
import {createHash} from 'node:crypto';
import yaml from 'js-yaml';
const args=new Set(process.argv.slice(2));
const pkg=JSON.parse(fs.readFileSync('package.json','utf8'));
const config=JSON.parse(fs.readFileSync('update.config.json','utf8'));
if(!/^[-\w.]+$/.test(config.owner)||!/^[-\w.]+$/.test(config.repo))throw Error('Invalid update.config.json');
const run=(cmd,argv)=>{const result=spawnSync(cmd,argv,{stdio:'inherit',env:process.env});if(result.status!==0)throw Error(`${cmd} failed (${result.status})`);};
if(!args.has('--metadata-only')){
 run('npm',['run','build']);
 const publishArgs=['--config.publish.provider=github',`--config.publish.owner=${config.owner}`,`--config.publish.repo=${config.repo}`];
 if(process.platform==='linux'){
  run('npx',['electron-builder','--win','dir','--x64','--publish','never',...publishArgs]);
  const installer=fs.readFileSync('build/installer.nsi','utf8');
  if(!installer.includes(`Jazb-${pkg.version}-x64.exe`))throw Error('Update build/installer.nsi version first');
  const result=spawnSync('makensis',['installer.nsi'],{cwd:'build',stdio:'inherit'});
  if(result.status!==0)throw Error('Native NSIS failed');
  const {appBuilderPath}=await import('app-builder-bin');
  run(appBuilderPath,['blockmap','--input',`release/Jazb-${pkg.version}-x64.exe`,'--output',`release/Jazb-${pkg.version}-x64.exe.blockmap`]);
 }else run('npx',['electron-builder','--win','nsis','--x64','--publish','never',...publishArgs]);
}
const name=`Jazb-${pkg.version}-x64.exe`, file=path.join('release',name);
if(!fs.existsSync(file))throw Error('Installer missing: '+file);
const sha512=createHash('sha512').update(fs.readFileSync(file)).digest('base64');
const metadata={version:pkg.version,files:[{url:name,sha512,size:fs.statSync(file).size}],path:name,sha512,releaseDate:new Date().toISOString()};
fs.writeFileSync('release/latest.yml',yaml.dump(metadata));
if(!args.has('--metadata-only')&&!fs.existsSync(file+'.blockmap'))throw Error('Builder did not produce installer blockmap');
console.log('Verified SHA-512 metadata: release/latest.yml');
if(args.has('--upload')){
 const repository=`${config.owner}/${config.repo}`,tag=`v${pkg.version}`;
 if(!fs.existsSync(file+'.blockmap'))throw Error('Blockmap missing; rebuild with electron-builder NSIS first');
 const exists=spawnSync('gh',['release','view',tag,'--repo',repository],{stdio:'ignore'});
 if(exists.status!==0)run('gh',['release','create',tag,'--repo',repository,'--title',`Jazb ${pkg.version}`,'--notes-file',args.has('--notes')?'RELEASE-NOTES.md':'UPDATE-AR.md','--draft']);
 run('gh',['release','upload',tag,file,file+'.blockmap','release/latest.yml','--repo',repository,'--clobber']);
 console.log('Assets uploaded. Publish the GitHub draft when ready.');
}else console.log('No upload requested. Use --upload to upload release assets with gh.');
