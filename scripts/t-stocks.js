global.window = {};
require('../src/stocks.js');
const S = window.VLStocks;

const fx = { base: 'CNY', rates: { CNY: 1, HKD: 1.08, USD: 0.14, JPY: 21.5, TWD: 4.5 } };

function assert(name, actual, expected, tol = 0.01) {
  const ok = Math.abs(actual - expected) <= tol;
  console.log(`${ok ? 'PASS' : 'FAIL'}  ${name}: ${actual.toFixed(4)} (期望 ${expected})`);
  return ok;
}

// 1. 移动加权平均成本：两笔买入 → 卖出
const stock1 = {
  id: 's1', market: 'A',
  trades: [
    { type: 'buy', date: '2026-01-10', quantity: 100, price: 10, fee: 5 },
    { type: 'buy', date: '2026-02-10', quantity: 100, price: 12, fee: 5 },
    { type: 'sell', date: '2026-03-10', quantity: 100, price: 15, fee: 5 }
  ]
};
const r1 = S.replay(stock1.trades, { price: 16, prevClose: 15.5 }, 1);
console.log('\n[1] 移动加权平均');
assert('剩余股数', r1.shares, 100, 0);
// 总成本 1005+1205=2210, 均价 11.05, 卖 100 结转 1105, 净收 1495, 已实现 390
assert('持仓成本', r1.costTotal, 1105);
assert('每股均价', r1.avgCost, 11.05);
assert('已实现盈亏', r1.realized, 390);
assert('持仓市值', r1.marketValue, 1600);
assert('浮动盈亏', r1.unrealized, 495);
assert('累计收益', r1.totalPnl, 885);
// 收益率 = 885 / 买入总额 2210
assert('收益率', r1.returnRate * 100, 885 / 2210 * 100, 0.05);
// 2. 分红 + 送股
console.log('\n[2] 分红与送股');
const stock2 = {
  id: 's2', market: 'A',
  trades: [
    { type: 'buy', date: '2026-01-05', quantity: 1000, price: 20, fee: 0 },
    { type: 'dividend', date: '2026-06-01', quantity: 1000, price: 0.5 }, // 每股派 0.5
    { type: 'bonus', date: '2026-06-01', quantity: 100, price: 0 }        // 每 10 送 1
  ]
};
const r2 = S.replay(stock2.trades, { price: 18, prevClose: 18 }, 1);
assert('送股后股数', r2.shares, 1100);
assert('总成本不变', r2.costTotal, 20000);
assert('摊薄后均价', r2.avgCost, 20000 / 1100);
assert('现金分红', r2.dividendsCash, 500);
assert('已实现（分红）', r2.realized, 500);
assert('浮动盈亏', r2.unrealized, 1100 * 18 - 20000);

// 3. 多币种折算
console.log('\n[3] 多币种折算');
const p = S.portfolio([
  { id: 'a', market: 'A', trades: [{ type: 'buy', date: '2026-01-01', quantity: 100, price: 10, fee: 0 }] },
  { id: 'b', market: 'HK', trades: [{ type: 'buy', date: '2026-01-01', quantity: 100, price: 50, fee: 0 }] },
  { id: 'c', market: 'US', trades: [{ type: 'buy', date: '2026-01-01', quantity: 10, price: 100, fee: 0 }] }
], {
  a: { price: 12, prevClose: 12 },
  b: { price: 60, prevClose: 60 },
  c: { price: 120, prevClose: 120 }
}, fx);

const hkdRate = 1 / 1.08;
const usdRate = 1 / 0.14;
assert('HKD→CNY 汇率', S.rateToCNY('HKD', fx), hkdRate, 0.0001);
assert('组合总市值CNY', p.marketValueCNY,
  100 * 12 + 100 * 60 * hkdRate + 10 * 120 * usdRate, 0.5);
assert('组合总成本CNY', p.costCNY,
  100 * 10 + 100 * 50 * hkdRate + 10 * 100 * usdRate, 0.5);

// 4. 卖出超过持仓（脏数据防御）
console.log('\n[4] 脏数据防御');
const r4 = S.replay([
  { type: 'buy', date: '2026-01-01', quantity: 10, price: 10, fee: 0 },
  { type: 'sell', date: '2026-01-02', quantity: 999, price: 20, fee: 0 }
], null, 1);
assert('超额卖出后股数不为负', r4.shares, 0);
assert('无行情时用最近成交价兜底', r4.price, 20);

// 5. 零成本账户不除零
console.log('\n[5] 边界');
const r5 = S.replay([], null, 1);
assert('空账户收益率', r5.returnRate, 0);
assert('空账户均价', r5.avgCost, 0);
