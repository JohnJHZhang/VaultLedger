global.window = {};
require('../src/debt.js');
const D = window.VLDebt;

let pass = 0, fail = 0;
function assert(name, actual, expected, tol = 0.02) {
  const ok = Math.abs(actual - expected) <= tol;
  ok ? pass++ : fail++;
  console.log(`${ok ? 'PASS' : 'FAIL'}  ${name}: ${actual} (期望 ${expected})`);
}

console.log('=== 正向试算 ===');
// 等额本息：18万，7.2%，24 期
const q1 = D.quote(180000, 7.2, 24, 'equalInstallment');
console.log('等额本息月供', q1.firstPayment, '总还', q1.totalPayment, '总息', q1.totalInterest);
// 手算：r=0.006, n=24 -> A = 180000*0.006*1.006^24/(1.006^24-1)
const r = 0.006, n = 24, f = Math.pow(1 + r, n);
const A = 180000 * r * f / (f - 1);
assert('等额本息月供', q1.firstPayment, Math.round(A * 100) / 100);

// 等额本金：9.6万，4.35%，36 期
const q2 = D.quote(96000, 4.35, 36, 'equalPrincipal');
assert('等额本金首期', q2.firstPayment, 96000/36 + 96000*(0.0435/12));
assert('等额本金末期', q2.lastPayment, 96000/36 + 96000*(0.0435/12)/36);

// 先息后本
const q3 = D.quote(50000, 6, 12, 'interestFirst');
assert('先息后本月供', q3.firstPayment, 50000*0.06/12);
assert('先息后本总息', q3.totalInterest, 50000*0.06/12*12);

console.log('\n=== 反算年利率（双向校验）===');
const methods = ['equalInstallment', 'equalPrincipal', 'interestFirst'];
const termsList = [3, 6, 9, 12, 24, 36, 48, 60];
let maxErr = 0;
for (const m of methods) {
  for (const t of termsList) {
    const P = 100000, rate = 7.2;
    const total = D.totalPayment(P, rate, t, m);
    const back = D.impliedAnnualRate(P, total, t, m);
    const err = back === null ? 999 : Math.abs(back - rate) / rate;
    if (err > maxErr) maxErr = err;
    if (err > 0.0005) console.log(`  FAIL ${m} ${t}期: 反算 ${back} vs ${rate}`);
  }
}
console.log(`反算最大相对误差: ${(maxErr * 100).toFixed(5)}%`);
assert('反算误差 < 0.05%', maxErr * 100, 0, 0.05);

console.log('\n=== 还款计划完整性 ===');
for (const m of methods) {
  const sched = D.schedule(100000, 6, 12, m, '2026-01-15');
  const sumP = sched.reduce((a, s) => a + s.principalPart, 0);
  const sumI = sched.reduce((a, s) => a + s.interestPart, 0);
  const lastRemain = sched[sched.length - 1].remaining;
  const okP = Math.abs(sumP - 100000) < 0.05;
  const okR = Math.abs(lastRemain) < 0.05;
  okP && okR ? pass++ : fail++;
  console.log(`${okP && okR ? 'PASS' : 'FAIL'}  ${m}: 本金合计 ${sumP.toFixed(2)}, 末期余额 ${lastRemain.toFixed(2)}, 利息合计 ${sumI.toFixed(2)}`);
}

console.log('\n=== 边界 ===');
assert('零利率等额本息', D.totalPayment(12000, 0, 12, 'equalInstallment'), 12000);
assert('无解（总还<本金）', D.impliedAnnualRate(100000, 90000, 12, 'equalInstallment') === null ? 1 : 0, 1);
console.log(`\n结果: ${pass} 通过, ${fail} 失败`);
