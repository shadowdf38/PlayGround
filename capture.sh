#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"

: "${CAPTURE_URL:?Set CAPTURE_URL}" "${CAPTURE_DIR:?Set CAPTURE_DIR}"
/usr/bin/time -p mkdir -p "$CAPTURE_DIR"

/usr/bin/time -p node <<'NODE'
const fs = require('fs');
const path = require('path');
const {createRequire}=require('module');
const runtime=path.join(process.env.HOME,'.local/share/omgithub-playwright');
const req=createRequire(path.join(runtime,'package.json')); const {chromium}=req('playwright');
const cfg=JSON.parse(fs.readFileSync(path.join(runtime,process.platform==='darwin'?'metal.json':'linux.json'),'utf8'));
if(process.platform==='linux')process.env.DISPLAY||=':'+fs.readFileSync(path.join(runtime,'display'),'utf8').trim();
const url=process.env.CAPTURE_URL, out=process.env.CAPTURE_DIR; let browser;
(async()=>{try{browser=await chromium.launch({...cfg.browser.launchOptions,timeout:30000});for(const [name,width,height] of [['desktop',1440,900],['mobile',390,844]]){const page=await browser.newPage({viewport:{width,height}});page.setDefaultTimeout(30000);const defects=[];page.on('pageerror',e=>defects.push(e.message));try{const res=await page.goto(url,{waitUntil:'load',timeout:45000});if(!res||!res.ok()){const status=res?.status();throw Object.assign(new Error('Navigation failed: HTTP '+status),{exitCode:[408,429,500,502,503,504].includes(status)?75:1})}}catch(e){if(!e.exitCode)e.exitCode=75;throw e}
await page.locator('body').waitFor({state:'visible',timeout:30000});await page.waitForFunction(()=>document.fonts.status==='loaded');await page.waitForTimeout(1200);
const rendered=await page.evaluate(()=>({title:document.title,button:document.querySelector('#startBtn')?.textContent?.trim(),canvas:!!document.querySelector('#canvas'),w:innerWidth,h:innerHeight}));if(!rendered.canvas||rendered.button!=='ابدأ التحدي'||rendered.w<320||rendered.h<500)throw Object.assign(new Error('Rendering defect: '+JSON.stringify(rendered)),{exitCode:1});
await page.screenshot({path:path.join(out,'final-'+name+'.png'),timeout:30000});await page.close();if(defects.length)throw Object.assign(new Error('JavaScript/rendering defect: '+defects.join('; ')),{exitCode:1});console.log('Captured '+name+' '+width+'x'+height)}}catch(e){console.error(e.message||e);process.exitCode=e.exitCode||1}finally{if(browser)await browser.close()}})();
NODE
