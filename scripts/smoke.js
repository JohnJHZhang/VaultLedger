// 用 jsdom 无法完全模拟 Electron，这里做静态一致性检查：
// 校验所有 Shell.register 的路由都有对应 NAV 项，且所有依赖的全局对象都已定义
const fs = require('fs');
const path = require('path');

const root = path.join(__dirname, '..');
const files = ['src/crypto.js','src/parse.js','src/csv.js','src/stocks.js','src/debt.js','src/ui.js'];
files.forEach(f => { global.window = global.window || {}; require(path.join(root, f)); });

const NAV = fs.readFileSync(path.join(root, 'src/views/shell.js'), 'utf8');
const routes = [...NAV.matchAll(/route: '([a-z]+)'/g)].map(m => m[1]);
console.log('侧边栏路由:', [...new Set(routes)].join(', '));

const registered = [];
for (const d of fs.readdirSync(path.join(root, 'src/views'))) {
  const src = fs.readFileSync(path.join(root, 'src/views', d), 'utf8');
  const m = [...src.matchAll(/Shell\.register\('([a-z]+)'/g)].map(x => x[1]);
  m.forEach(r => registered.push({ route: r, file: d }));
}
console.log('已注册视图:', registered.map(r => r.route).join(', '));

const missing = [...new Set(routes)].filter(r => !registered.find(x => x.route === r));
const extra = registered.filter(r => !routes.includes(r.route));
console.log(missing.length ? '❌ 缺少视图: ' + missing.join(', ') : '✅ 所有路由都有视图');
if (extra.length) console.log('⚠️ 多余注册:', extra.map(e => e.route + '@' + e.file).join(', '));

// 校验 index.html 引入顺序
const html = fs.readFileSync(path.join(root, 'index.html'), 'utf8');
const order = [...html.matchAll(/<script src="([^"]+)"><\/script>/g)].map(m => m[1]);
console.log('\n脚本加载顺序:');
order.forEach((s, i) => {
  const exists = fs.existsSync(path.join(root, s));
  console.log(`  ${i + 1}. ${s} ${exists ? '' : '❌ 文件不存在'}`);
});

// 依赖顺序检查：store 必须在 views 之前，ui 必须在所有 views 之前
const idx = (n) => order.indexOf('src/' + n + '.js');
const checks = [
  ['ui.js before store.js', idx('ui') < idx('store')],
  ['store.js before views', idx('store') < order.findIndex(o => o.includes('views/'))],
  ['crypto before store', idx('crypto') < idx('store')],
  ['debt before views', idx('debt') < order.findIndex(o => o.includes('views/'))],
  ['stocks before views', idx('stocks') < order.findIndex(o => o.includes('views/'))],
  ['app.js last', order[order.length - 1] === 'src/app.js']
];
console.log('');
checks.forEach(([n, ok]) => console.log(`${ok ? '✅' : '❌'} ${n}`));
