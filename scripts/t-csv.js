global.window = {};
require('../src/csv.js');
const C = window.VLCsv;

function show(title, text) {
  const r = C.analyze(text);
  console.log('\n=== ' + title + ' ===');
  console.log('delim=' + JSON.stringify(r.delimiter), 'headers=', r.headers, 'map=', r.map);
  console.log('records=' + r.records.length, 'warnings=' + r.warnings.length);
  r.records.slice(0, 4).forEach(x => console.log('  ', JSON.stringify(x)));
  if (r.warnings.length) console.log('  WARN:', r.warnings.slice(0, 3));
}

show('标准支出表', `日期,金额,收支,分类,账户,备注
2026-12-01,-268.50,支出,购物,支付宝,超市采购
2026-12-02,-38.00,支出,餐饮,微信,午餐
2026-12-09,18600.00,收入,工资薪金,银行卡,12月工资`);

show('银行借贷分离', `交易日期,交易摘要,借方发生额,贷方发生额,对方户名
20261201,超市消费,268.50,,
20261205,工资代发,,18600.00,公司
20261208,退回货款,,120.00,商户`);

show('带引号与千分位', `日期;商品;金额;支付方式
2026/12/03;"超市, 生鲜";"1,268.00";信用卡
2026/12/04;咖啡;¥32;现金`);

show('Tab 分隔', `日期\t金额\t类型\t说明
2026-12-06\t88\t支出\t电影票
2026-12-07\t2400\t收入\t兼职费`);

show('缺金额列', `日期,说明
2026-12-06,没有金额`);
