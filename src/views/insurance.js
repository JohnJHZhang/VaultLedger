/* =========================================================================
 * 五险一金：缴费基数、六项明细、个人/单位对比、个税与到手工资
 * ========================================================================= */
(function (global) {
  'use strict';
  const { h, money, num } = UI;

  const PRESETS = [
    { city: '北京', low: 6821, high: 35283 },
    { city: '上海', low: 7384, high: 36921 },
    { city: '广州', low: 5284, high: 26421 },
    { city: '深圳', low: 4492, high: 27501 },
    { city: '杭州', low: 4462, high: 24930 },
    { city: '成都', low: 4071, high: 20355 },
    { city: '南京', low: 4494, high: 24042 },
    { city: '自定义', low: 6000, high: 40000 }
  ];

  const DEFAULT_RATES = [
    { name: '养老保险', personal: 8, company: 16, fixed: 0 },
    { name: '医疗保险', personal: 2, company: 9.5, fixed: 3 },
    { name: '失业保险', personal: 0.5, company: 0.5, fixed: 0 },
    { name: '工伤保险', personal: 0, company: 0.4, fixed: 0 },
    { name: '生育保险', personal: 0, company: 0.8, fixed: 0 },
    { name: '住房公积金', personal: 12, company: 12, fixed: 0 }
  ];

  function getParams() {
    const s = Store.state.settings;
    if (!s.insurance) {
      s.insurance = { city: '北京', base: 12000, housingRate: 12, specialDeduction: 0, customRates: false };
    }
    if (!s.insurance.rates) s.insurance.rates = JSON.parse(JSON.stringify(DEFAULT_RATES));
    return s.insurance;
  }

  async function setParams(patch) {
    const s = Store.state.settings;
    s.insurance = Object.assign(getParams(), patch);
    await Store.saveSettings();
  }

  /* 计算 */
  function compute(p) {
    const preset = PRESETS.find(x => x.city === p.city) || PRESETS[0];
    const low = p.customRates && p.baseLow ? p.baseLow : preset.low;
    const high = p.customRates && p.baseHigh ? p.baseHigh : preset.high;
    const base = Math.min(Math.max(Number(p.base) || 0, low), high);

    const rates = p.rates || DEFAULT_RATES;
    const rows = rates.map(r => {
      const personalRate = r.name === '住房公积金' ? (Number(p.housingRate) || r.personal) : r.personal;
      const pi = base * personalRate / 100 + (Number(r.fixed) || 0);
      const co = base * r.company / 100;
      return {
        name: r.name,
        personalRate,
        companyRate: r.company,
        personal: Math.round(pi * 100) / 100,
        company: Math.round(co * 100) / 100
      };
    });

    const personalTotal = rows.reduce((a, r) => a + r.personal, 0);
    const companyTotal = rows.reduce((a, r) => a + r.company, 0);

    const gross = Number(p.grossOverride) || 0;
    const salary = gross > 0 ? gross : base;

    // 个税：累计预扣的简化月度估算
    const taxableBase = Math.max(0, salary - personalTotal - (Number(p.specialDeduction) || 0) - 5000);
    const tax = calcTax(taxableBase);
    const net = salary - personalTotal - tax;

    return {
      base, low, high, salary, rows,
      personalTotal, companyTotal,
      socialPersonal: rows.filter(r => r.name !== '住房公积金').reduce((a, r) => a + r.personal, 0),
      socialCompany: rows.filter(r => r.name !== '住房公积金').reduce((a, r) => a + r.company, 0),
      fundPersonal: rows.filter(r => r.name === '住房公积金').reduce((a, r) => a + r.personal, 0),
      fundCompany: rows.filter(r => r.name === '住房公积金').reduce((a, r) => a + r.company, 0),
      tax,
      net,
      totalCost: salary + companyTotal,
      effectiveRate: salary > 0 ? (salary - net) / salary : 0
    };
  }

  /* 月度个税（简化：月度税率表，不与累计预扣法逐月累进） */
  function calcTax(taxable) {
    if (taxable <= 0) return 0;
    const brackets = [
      [3000, 0.03, 0],
      [12000, 0.10, 210],
      [25000, 0.20, 1410],
      [35000, 0.25, 2660],
      [55000, 0.30, 4410],
      [80000, 0.35, 7160],
      [Infinity, 0.45, 15160]
    ];
    for (const [cap, rate, deduct] of brackets) {
      if (taxable <= cap) return Math.round((taxable * rate - deduct) * 100) / 100;
    }
    return 0;
  }

  function render() {
    const p = getParams();
    const r = compute(p);

    const wrap = h('div.col', { style: { gap: '14px' } });

    /* 参数区 */
    const citySel = h('select.select', {
      onchange: async (e) => {
        const city = e.target.value;
        const preset = PRESETS.find(x => x.city === city);
        await setParams({ city, base: Math.round((preset.low + preset.high) / 2) });
        Store.emit();
      }
    }, ...PRESETS.map(x => h('option', { value: x.city, selected: p.city === x.city }, x.city)));

    const baseInput = h('input.input', {
      type: 'number', value: String(p.base),
      onchange: async (e) => { await setParams({ base: Number(e.target.value) || 0 }); Store.emit(); }
    });

    const grossInput = h('input.input', {
      type: 'number', value: p.grossOverride ? String(p.grossOverride) : '',
      placeholder: '默认等于缴费基数',
      onchange: async (e) => { await setParams({ grossOverride: Number(e.target.value) || 0 }); Store.emit(); }
    });

    const housingInput = h('input.input', {
      type: 'number', value: String(p.housingRate || 12), min: '5', max: '12',
      onchange: async (e) => { await setParams({ housingRate: Number(e.target.value) || 12 }); Store.emit(); }
    });

    const deductInput = h('input.input', {
      type: 'number', value: String(p.specialDeduction || 0),
      onchange: async (e) => { await setParams({ specialDeduction: Number(e.target.value) || 0 }); Store.emit(); }
    });

    wrap.appendChild(h('div.card',
      h('div.card-head',
        h('h3', '缴费参数'),
        h('div.actions', h('span.tiny.muted',
          `基数区间 ${num(r.low, 0)} – ${num(r.high, 0)}`))
      ),
      h('div', { style: { padding: '16px 18px' } },
        h('div', {
          style: { display: 'grid', gridTemplateColumns: 'repeat(5, 1fr)', gap: '12px' }
        },
          field('城市', citySel),
          field('缴费基数', baseInput),
          field('税前月薪', grossInput),
          field('公积金比例 %', housingInput),
          field('专项附加扣除', deductInput)
        ),
        r.base !== Number(p.base) ? h('div.hint-box', { style: { marginTop: '12px' } },
          `缴费基数已按 ${p.city} 的区间自动调整：${num(Number(p.base))} → ${num(r.base)}`) : null
      )
    ));

    /* 结果卡 */
    wrap.appendChild(h('div.grid.grid-4',
      kpi('税前月薪', money(r.salary), 'var(--ink)'),
      kpi('个人缴纳', money(r.personalTotal), 'var(--warn)', '占工资 ' + (r.personalTotal / r.salary * 100).toFixed(1) + '%'),
      kpi('个税', money(r.tax), 'var(--danger)', '起征点 5000'),
      kpi('税后到手', money(r.net), 'var(--ok)', '实际可支配')
    ));

    /* 六项明细 */
    const rows = h('tbody', ...r.rows.map(x =>
      h('tr',
        h('td', { style: { fontWeight: '600' } }, x.name),
        h('td', { class: 'ta-r', style: { color: 'var(--ink-3)' } }, x.personalRate.toFixed(1) + '%'),
        h('td', { class: 'ta-r', style: { color: 'var(--warn)', fontWeight: '600' } }, money(x.personal)),
        h('td', { class: 'ta-r', style: { color: 'var(--ink-3)' } }, x.companyRate.toFixed(1) + '%'),
        h('td', { class: 'ta-r', style: { color: 'var(--brand)', fontWeight: '600' } }, money(x.company)),
        h('td', { class: 'ta-r', style: { fontWeight: '700' } }, money(x.personal + x.company))
      )
    ));

    rows.appendChild(h('tr', { style: { background: '#fbfdff', fontWeight: '700' } },
      h('td', '合计'),
      h('td', ''),
      h('td', { class: 'ta-r', style: { color: 'var(--warn)' } }, money(r.personalTotal)),
      h('td', ''),
      h('td', { class: 'ta-r', style: { color: 'var(--brand)' } }, money(r.companyTotal)),
      h('td', { class: 'ta-r' }, money(r.personalTotal + r.companyTotal))
    ));

    wrap.appendChild(h('div.card',
      h('div.card-head',
        h('h3', '六项明细'),
        h('div.actions', h('span.tiny.muted', `社保基数 ${money(r.base)}`))
      ),
      h('div.table-wrap',
        h('table.tbl',
          h('thead', h('tr',
            h('th', '项目'),
            h('th', { class: 'ta-r' }, '个人比例'),
            h('th', { class: 'ta-r' }, '个人缴纳'),
            h('th', { class: 'ta-r' }, '单位比例'),
            h('th', { class: 'ta-r' }, '单位缴纳'),
            h('th', { class: 'ta-r' }, '合计')
          )),
          rows
        )
      )
    ));

    /* 对比 + 企业成本 */
    wrap.appendChild(h('div', {
      style: { display: 'grid', gridTemplateColumns: 'minmax(0,1fr) minmax(0,1fr)', gap: '14px' }
    },
      h('div.card',
        h('div.card-head', h('h3', '工资构成')),
        h('div', { style: { padding: '16px 18px' } },
          barRow('税前工资', r.salary, r.salary + r.companyTotal, '#94a3b8'),
          barRow('个人社保', r.socialPersonal, r.salary + r.companyTotal, 'var(--warn)'),
          barRow('个人公积金', r.fundPersonal, r.salary + r.companyTotal, '#0ea5e9'),
          barRow('个人所得税', r.tax, r.salary + r.companyTotal, 'var(--danger)'),
          barRow('税后到手', r.net, r.salary + r.companyTotal, 'var(--ok)'),
          h('div.divider'),
          barRow('单位社保', r.socialCompany, r.salary + r.companyTotal, '#7c5cf0'),
          barRow('单位公积金', r.fundCompany, r.salary + r.companyTotal, '#8b6fe8'),
          h('div.divider'),
          h('div.row-between',
            h('span', { style: { fontSize: '11.5px', fontWeight: '700' } }, '企业总成本'),
            h('span', { style: { fontSize: '15px', fontWeight: '700', color: 'var(--brand)' } },
              money(r.totalCost))
          )
        )
      ),
      h('div.card',
        h('div.card-head', h('h3', '实际负担率')),
        h('div', { style: { padding: '18px' } },
          h('div', {
            style: { textAlign: 'center', padding: '14px 0 18px' }
          },
            h('div', { style: { fontSize: '11px', color: 'var(--ink-4)', marginBottom: '6px' } },
              '个人综合扣减占税前工资'),
            h('div', {
              style: { fontSize: '32px', fontWeight: '700', color: 'var(--warn)', letterSpacing: '-1px' }
            }, (r.effectiveRate * 100).toFixed(2) + '%'),
            h('div', { style: { fontSize: '10.5px', color: 'var(--ink-4)', marginTop: '4px' } },
              `社保 + 公积金 + 个税 = ${money(r.salary - r.net)}`)
          ),
          h('div', { style: { display: 'grid', gridTemplateColumns: '1fr 1fr', gap: '12px' } },
            miniStat('个人缴纳', money(r.personalTotal), 'var(--warn)'),
            miniStat('单位缴纳', money(r.companyTotal), 'var(--brand)'),
            miniStat('社保合计', money(r.socialPersonal + r.socialCompany), 'var(--ink-2)'),
            miniStat('公积金合计', money(r.fundPersonal + r.fundCompany), '#0ea5e9')
          ),
          h('div.hint-box', { style: { marginTop: '14px' } },
            '个税按月度税率表简化计算，未模拟累计预扣法的逐月累进；' +
            '实际到手以单位代扣代缴结果为准。各城市基数区间为常用参考值，可自行调整。')
        )
      )
    ));

    return wrap;

    function field(label, control) {
      return h('div.field', { style: { marginBottom: 0 } }, h('label', label), control);
    }
  }

  function kpi(label, value, color, sub) {
    return h('div.kpi',
      h('div.kpi-label', label),
      h('div.kpi-value.sm', { style: { color } }, value),
      sub ? h('div.kpi-foot', h('span', sub)) : null
    );
  }

  function barRow(label, value, total, color) {
    const pctVal = total > 0 ? value / total : 0;
    return h('div', { style: { marginBottom: '9px' } },
      h('div', {
        style: { display: 'flex', justifyContent: 'space-between', fontSize: '10.5px', marginBottom: '4px' }
      },
        h('span', { style: { color: 'var(--ink-2)' } }, label),
        h('span', { style: { fontWeight: '600', fontVariantNumeric: 'tabular-nums' } },
          money(value) + ' · ' + (pctVal * 100).toFixed(1) + '%')
      ),
      UI.progressBar(pctVal, { height: 5, color })
    );
  }

  function miniStat(label, value, color) {
    return h('div',
      h('div', { style: { fontSize: '10px', color: 'var(--ink-4)' } }, label),
      h('div', { style: { fontSize: '13px', fontWeight: '700', color } }, value)
    );
  }

  global.InsuranceView = { compute, calcTax, PRESETS };
  Shell.register('insurance', { render });
})(window);
