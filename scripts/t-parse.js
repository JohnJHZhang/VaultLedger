global.window = {};
require('../src/parse.js');
const P = window.VLParse;

const txt = [
  '午餐 38 微信',
  '打车 25.5 支付宝',
  '2026-12-09 超市采购 268 支付宝',
  '12月9日 咖啡 -32',
  '工资 +18600 银行卡',
  '肯德基 45.8 元 支付宝 昨天',
  '房租 4800 元 信用卡 12月1日',
  '收到红包 200 微信',
  '看电影 68 支付宝；爆米花 25 微信',
  '乱七八糟没有金额'
].join('\n');

const r = P.parse(txt);
r.items.forEach((x, i) => {
  console.log((i + 1) + '.', x.date, x.kind.padEnd(7), String(x.amount).padStart(8), x.category.padEnd(5), x.wallet.padEnd(4), '| 备注:', x.note || '(空)');
});
console.log('SKIPPED:', JSON.stringify(r.skipped));
