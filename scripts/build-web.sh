#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
moon build --target js --release --deny-warn web_bridge
cp _build/js/release/build/web_bridge/web_bridge.js web/engine.mjs
mkdir -p dist
cp web/index.html web/styles.css web/app.mjs web/engine.mjs dist/
# Also produce a self-contained HTML file, which can be opened without a server.
node --input-type=module <<'JS'
import {readFileSync,writeFileSync} from 'node:fs';
let html=readFileSync('web/index.html','utf8');
const css=readFileSync('web/styles.css','utf8');
const engine=readFileSync('web/engine.mjs','utf8');
const app=readFileSync('web/app.mjs','utf8').replace("import { apply } from './engine.mjs';",'');
// The compiler emits a named ES export. Its internal function name need
// not be guessed: import the compiled bytes through a data: module URL.
const data='data:text/javascript;base64,'+Buffer.from(engine).toString('base64');
const module=`import { apply } from ${JSON.stringify(data)};\n${app}`.replace(/<\/script/gi,'<\\/script');
html=html.replace(/<link rel="stylesheet" href="styles\.css"\s*\/?>/,()=>`<style>${css}</style>`);
html=html.replace('<script type="module" src="app.mjs"></script>',()=>`<script type="module">${module}</script>`);
writeFileSync('dist/standalone.html',html);
JS
