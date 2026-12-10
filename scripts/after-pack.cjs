const {spawnSync}=require('node:child_process');
exports.default=async context=>{if(context.electronPlatformName!=='win32')return;const result=spawnSync(process.execPath,['scripts/patch-pe.mjs'],{stdio:'inherit'});if(result.status!==0)throw Error('PE branding failed');};
