/* =========================================================================
 * 报表：KPI、月度对比、结构环形、分类排行、消费洞察
 * ========================================================================= */
(function (global) {
  'use strict';
  const { h, money, pct, signedPct, compact } = UI;

  const PALETTE = ['#2f74d0', '#7c5cf0', '#0ea5e9', '#f0a13c', '#12b886',
                   '#e0566e', '#8b6fe8', '#38bdf8', '#94a3b8'];

  function render() {
    const st = Store.state;
    const month = st.month || UI.monthKey();
    const ms = Store.monthStats(month);
    const trend = Store.last12Months();

    const wrap = h('div.col', { style: { gap: '14px' } });

    /* 月份选择 */
    wrap.appendChild(h('div.row-between',
      h('div.row',
        h('button.icon-btn', {
          onclick: () => { Store.state.month = shift(month, -1); Store.emit(); }
        }, '‹'),
        h('div', { style: { fontSize: '13px', fontWeight: '700', minWidth: '110px', textAlign: 'center' } },
          UI.monthLabel(month)),
        h('button.icon-btn', {
          disabled: month >= UI.monthKey(),
          style: { opacity: month >= UI.monthKey() ? '.35' : '1' },
          onclick: () => {
            if (month >= UI.monthKey()) return;
            Store.state.month = shift(month, 1);
            Store.emit();
          }
        }, '›')
      ),
      h('div.tiny.muted', '报表口径：按记账日期归属月份')
    ));

    /* KPI 条 */
    const avgPerDay = ms.expense / new Date(
      Number(month.slice(0, 4)), Number(month.slice(5, 7)), 0
    ).getDate();

    wrap.appendChild(h('div.grid.grid-4',
      kpiCard('总支出', money(ms.expense), 'var(--danger)', '日均 ' + money(avgPerDay)),
      kpiCard('总收入', money(ms.income), 'var(--ok)', `${ms.list.filter(e => e.kind === 'income').length} 笔`),
      kpiCard('结余', money(ms.balance), ms.balance >= 0 ? 'var(--brand)' : 'var(--danger)',
        ms.income > 0 ? '结余率 ' + pct(ms.balance / ms.income) : '—'),
      kpiCard('日均支出', money(avgPerDay), 'var(--warn)', `${ms.list.length} 笔记录`)
    ));

    /* 趋势对比 */
    wrap.appendChild(h('div.card',
      h('div.card-head',
        h('h3', '近 12 月收支对比'),
        h('div.actions',
          legendDot('收入', 'var(--brand)'),
          legendDot('支出', '#7cc4f5')
        )
      ),
      h('div', { style: { padding: '12px 16px 16px' } },
        UI.barChart(trend, { height: 220 })
      )
    ));

    /* 双环形 + 排行 */
    const expGroups = Store.groupedByCategory(ms.list, 'expense');
    const incGroups = Store.groupedByCategory(ms.list, 'income');

    wrap.appendChild(h('div', {
      style: { display: 'grid', gridTemplateColumns: '1fr 1fr', gap: '14px' }
    },
      donutCard('支出结构', expGroups, ms.expense),
      donutCard('收入结构', incGroups, ms.income)
    ));

    /* 排行 + 洞察 */
    wrap.appendChild(h('div', {
      style: { display: 'grid', gridTemplateColumns: 'minmax(0,1.3fr) minmax(0,1fr)', gap: '14px' }
    },
      rankCard(expGroups, ms.expense),
      insightCard(ms, expGroups)
    ));

    return wrap;
  }

  function shift(key, delta) {
    const [y, m] = key.split('-').map(Number);
    const d = new Date(y, m - 1 + delta, 1);
    return `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}`;
  }

  function kpiCard(label, value, color, foot) {
    return h('div.kpi',
      h('div.kpi-label', label),
      h('div.kpi-value.sm', { style: { color } }, value),
      h('div.kpi-foot', h('span', foot))
    );
  }

  function legendDot(label, color) {
    return h('span', {
      style: { display: 'flex', alignItems: 'center', gap: '4px', fontSize: '10px', color: 'var(--ink-3)' }
    },
      h('span', { style: { width: '7px', height: '7px', borderRadius: '2px', background: color } }),
      label
    );
  }

  function donutCard(title, groups, total) {
    if (!groups.length) {
      return h('div.card',
        h('div.card-head', h('h3', title)),
        h('div.empty', { style: { padding: '30px' } }, h('p', '本月无数据'))
      );
    }

    const top = groups.slice(0, 5);
    const restVal = groups.slice(5).reduce((a, b) => a + b.value, 0);
    const data = top.map((g, i) => ({ label: g.category, value: g.value, color: PALETTE[i] }));
    if (restVal > 0) data.push({ label: '其他', value: restVal, color: '#c3cfdf' });

    return h('div.card',
      h('div.card-head', h('h3', title)),
      h('div', {
        style: { padding: '16px 18px', display: 'flex', alignItems: 'center', gap: '16px' }
      },
        UI.donut(data, {
          size: 124,
          thickness: 17,
          centerTitle: '合计',
          centerValue: compact(total)
        }),
        h('div', { style: { flex: 1, minWidth: 0, display: 'flex', flexDirection: 'column', gap: '6px' } },
          ...data.map(d =>
            h('div', { style: { display: 'flex', alignItems: 'center', gap: '6px', fontSize: '10.5px' } },
              h('span', {
                style: { width: '6px', height: '6px', borderRadius: '2px', background: d.color, flexShrink: 0 }
              }),
              h('span.ellipsis', { style: { flex: 1, color: 'var(--ink-2)' } }, d.label),
              h('span', {
                style: { fontWeight: '700', fontVariantNumeric: 'tabular-nums' }
              }, compact(d.value)),
              h('span', {
                style: { color: 'var(--ink-4)', width: '30px', textAlign: 'right' }
              }, (d.value / Math.max(1, total) * 100).toFixed(0) + '%')
            )
          )
        )
      )
    );
  }

  function rankCard(groups, total) {
    const body = h('div.card',
      h('div.card-head', h('h3', '支出分类排行'))
    );

    if (!groups.length) {
      body.appendChild(h('div.empty', { style: { padding: '30px' } }, h('p', '本月无支出')));
      return body;
    }

    const maxVal = groups[0].value;
    const list = h('div', { style: { padding: '6px 18px 14px' } });

    groups.slice(0, 8).forEach((g, i) => {
      const c = Store.parseCategory(g.category);
      list.appendChild(h('div', { style: { padding: '8px 0', borderBottom: i < 7 ? '1px solid var(--line-soft)' : 'none' } },
        h('div', {
          style: { display: 'flex', alignItems: 'center', gap: '8px', marginBottom: '5px' }
        },
          h('span', {
            style: {
              width: '17px', height: '17px', borderRadius: '5px', flexShrink: 0,
              background: i < 3 ? 'var(--brand-soft)' : '#f1f5fb',
              color: i < 3 ? 'var(--brand-dark)' : 'var(--ink-3)',
              display: 'flex', alignItems: 'center', justifyContent: 'center',
              fontSize: '9px', fontWeight: '700'
            }
          }, String(i + 1)),
          h('span', { style: { fontSize: '11.5px', fontWeight: '600', flex: 1 } },
            Store.CATEGORY_ICON[c.base] + ' ' + c.base + (c.detail ? ' · ' + c.detail : '')),
          h('span', {
            style: { fontSize: '11.5px', fontWeight: '700', fontVariantNumeric: 'tabular-nums' }
          }, money(g.value)),
          h('span', {
            style: { fontSize: '10px', color: 'var(--ink-4)', width: '38px', textAlign: 'right' }
          }, (g.value / Math.max(1, total) * 100).toFixed(1) + '%')
        ),
        h('div', {
          style: { height: '4px', background: 'var(--line-soft)', borderRadius: '99px', overflow: 'hidden' }
        }, h('div', {
          style: {
            width: (g.value / maxVal * 100).toFixed(1) + '%',
            height: '100%',
            background: PALETTE[i % PALETTE.length],
            borderRadius: '99px'
          }
        }))
      ));
    });

    body.appendChild(list);
    return body;
  }

  function insightCard(ms, groups) {
    const list = ms.list;
    const biggest = list.filter(e => e.kind === 'expense')
      .sort((a, b) => b.amount - a.amount)[0];

    const statuses = Store.budgetStatus(UI.monthKey() === (Store.state.month || UI.monthKey())
      ? Store.state.month : Store.state.month);
    const over = statuses.filter(s => s.over);
    const warned = statuses.filter(s => s.warned);

    const items = [];

    if (biggest) {
      items.push(insight('最大单笔支出',
        `${Store.CATEGORY_ICON[Store.parseCategory(biggest.category).base] || ''} ${biggest.category}`,
        money(biggest.amount),
        UI.relDate(biggest.date) + (biggest.note ? ' · ' + biggest.note : ''),
        'var(--warn)'));
    }

    if (groups.length) {
      const top3 = groups.slice(0, 3);
      const top3Sum = top3.reduce((a, b) => a + b.value, 0);
      items.push(insight('支出集中度',
        top3.map(g => g.category).join(' / '),
        pct(top3Sum / Math.max(1, ms.expense)),
        `前三类合计 ${money(top3Sum)}`,
        'var(--brand)'));
    }

    const dayCount = new Set(list.map(e => e.date)).size;
    if (dayCount > 0) {
      items.push(insight('记账频率',
        `本月记账 ${dayCount} 天`,
        (ms.list.length / dayCount).toFixed(1) + ' 笔/天',
        `平均每天 ${money(ms.expense / dayCount)}`,
        'var(--ink-2)'));
    }

    if (over.length) {
      items.push(insight('超预算项',
        over.map(s => s.budget.scope === 'total' ? '总预算' : s.budget.category).join(' / '),
        over.length + ' 项',
        '建议调整预算或控制开支',
        'var(--danger)'));
    } else if (warned.length) {
      items.push(insight('接近上限',
        warned.map(s => s.budget.scope === 'total' ? '总预算' : s.budget.category).join(' / '),
        warned.length + ' 项',
        '已用超过预警阈值',
        'var(--warn)'));
    }

    if (ms.income > 0) {
      items.push(insight('结余率', '储蓄能力',
        pct(ms.balance / ms.income),
        ms.balance >= 0 ? '收入大于支出' : '本月支出超过收入',
        ms.balance >= 0 ? 'var(--ok)' : 'var(--danger)'));
    }

    const body = h('div.card',
      h('div.card-head', h('h3', '消费洞察')),
      items.length
        ? h('div', { style: { padding: '8px 18px 16px' } },
            ...items.map(it => h('div', {
              style: {
                padding: '10px 0',
                borderBottom: '1px solid var(--line-soft)'
              }
            },
              h('div', {
                style: { display: 'flex', alignItems: 'baseline', gap: '8px', marginBottom: '3px' }
              },
                h('span', { style: { fontSize: '10px', color: 'var(--ink-4)', width: '72px', flexShrink: 0 } },
                  it.label),
                h('span', {
                  style: { fontSize: '11.5px', fontWeight: '600', flex: 1, minWidth: 0,
                           overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap' }
                }, it.value),
                h('span', { style: { fontSize: '11.5px', fontWeight: '700', color: it.color } }, it.metric)
              ),
              h('div', { style: { fontSize: '10px', color: 'var(--ink-4)', paddingLeft: '80px' } }, it.sub)
            ))
          )
        : h('div.empty', { style: { padding: '28px' } }, h('p', '本月数据不足，无法生成洞察'))
    );

    return body;
  }

  function insight(label, value, metric, sub, color) {
    return { label, value, metric, sub, color };
  }

  Shell.register('reports', { render });
})(window);
