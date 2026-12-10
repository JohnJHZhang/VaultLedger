/* =========================================================================
 * 股票管理：持仓 / 盈亏 / 行情
 * ========================================================================= */
(function (global) {
  'use strict';
  const { h, money, moneySigned, num, pct, signedPct, compact } = UI;

  let tab = 'holdings';
  let sortKey = 'value';

  function render() {
    const st = Store.state;
    const pf = VLStocks.portfolio(st.stocks, st.quotes, st.fx);

    const wrap = h('div.col', { style: { gap: '14px' } });

    /* KPI */
    wrap.appendChild(h('div.grid.grid-4',
      kpiCard('持仓市值', money(pf.marketValueCNY), 'var(--ink)', '折算人民币'),
      kpiCard('持仓成本', money(pf.costCNY), 'var(--ink-2)', `${pf.rows.filter(r => r.stats.shares > 0).length} 只在仓`),
      kpiCard('浮动盈亏', moneySigned(pf.unrealizedCNY), UI.trendColor(pf.unrealizedCNY),
        signedPct(pf.unrealizedRate) + ' 持仓收益率'),
      kpiCard('累计盈亏', moneySigned(pf.totalPnl), UI.trendColor(pf.totalPnl),
        '已实现 ' + moneySigned(pf.realizedCNY))
    ));

    /* 今日变动条 */
    if (pf.rows.length) {
      wrap.appendChild(todayBar(pf));
    }

    /* 工具栏 */
    const lastUpdate = st.quotesAt
      ? new Date(st.quotesAt).toLocaleString('zh-CN', { hour12: false })
      : '尚未更新';

    wrap.appendChild(h('div.row-between', { style: { flexWrap: 'wrap', gap: '10px' } },
      h('div.seg',
        h('button' + (tab === 'holdings' ? '.on' : ''), {
          onclick: () => { tab = 'holdings'; Store.emit(); }
        }, '持仓'),
        h('button' + (tab === 'pnl' ? '.on' : ''), {
          onclick: () => { tab = 'pnl'; Store.emit(); }
        }, '盈亏报表')
      ),
      h('div.row',
        h('span.tiny.muted', { style: { marginRight: '4px' } },
          st.quotesLoading ? '行情更新中…' : '行情 ' + lastUpdate),
        h('button.btn.btn-ghost.btn-sm', {
          onclick: () => Store.refreshQuotes(false),
          disabled: st.quotesLoading
        }, '↻ 刷新股价'),
        h('button.btn.btn-primary.btn-sm', {
          onclick: () => editStock(null)
        }, '＋ 添加持仓')
      )
    ));

    if (!st.stocks.length) {
      wrap.appendChild(h('div.card', h('div.empty',
        h('div.big', '↗'),
        h('p', '还没有持仓记录。添加股票后，系统会自动计算持仓成本、浮动盈亏与已实现盈亏，' +
               '并按实时行情更新市值，投资资产会一并计入净资产。'),
        h('div', {
          style: {
            display: 'flex', gap: '8px', marginTop: '10px', flexWrap: 'wrap', justifyContent: 'center'
          }
        },
          ...VLStocks.MARKETS.map(m =>
            h('span.tag.gray', { style: { fontSize: '10px' } }, m.label)
          )
        ),
        h('button.btn.btn-primary.btn-sm.mt-16', {
          onclick: () => editStock(null)
        }, '添加第一只')
      )));
      return wrap;
    }

    wrap.appendChild(tab === 'holdings' ? holdingsTable(pf) : pnlView(pf));

    return wrap;
  }

  function kpiCard(label, value, color, foot) {
    return h('div.kpi',
      h('div.kpi-label', label),
      h('div.kpi-value.sm', { style: { color } }, value),
      h('div.kpi-foot', h('span', foot))
    );
  }

  function todayBar(pf) {
    const chg = pf.dayChangeCNY;
    const base = pf.marketValueCNY - chg;
    const chgPct = base > 0 ? chg / base : 0;
    const color = UI.trendColor(chg);

    return h('div.card', {
      style: {
        padding: '12px 18px', display: 'flex', alignItems: 'center', gap: '16px',
        background: chg > 0 ? 'linear-gradient(90deg, #fef6f6, #fff)' :
                    chg < 0 ? 'linear-gradient(90deg, #f2fbf7, #fff)' : '#fff',
        flexWrap: 'wrap'
      }
    },
      h('div',
        h('div', { style: { fontSize: '10px', color: 'var(--ink-4)', marginBottom: '2px' } }, '今日浮动'),
        h('div', {
          style: { fontSize: '17px', fontWeight: '700', color, fontVariantNumeric: 'tabular-nums' }
        }, moneySigned(chg))
      ),
      h('div', {
        style: { fontSize: '11px', fontWeight: '600', color, padding: '3px 8px',
                 background: chg > 0 ? 'var(--up-soft)' : chg < 0 ? 'var(--down-soft)' : '#f1f5fb',
                 borderRadius: '6px' }
      }, signedPct(chgPct)),
      h('div', { style: { marginLeft: 'auto', display: 'flex', gap: '20px', flexWrap: 'wrap' } },
        tinyStat('累计分红', money(pf.dividendsCNY), 'var(--ok)'),
        tinyStat('累计费用', money(pf.feesCNY), 'var(--ink-2)'),
        tinyStat('累计投入', money(pf.investedCNY), 'var(--ink-2)')
      )
    );

    function tinyStat(label, value, color) {
      return h('div',
        h('div', { style: { fontSize: '9.5px', color: 'var(--ink-4)' } }, label),
        h('div', { style: { fontSize: '12px', fontWeight: '700', color } }, value)
      );
    }
  }

  /* ==================== 持仓表 ==================== */

  function holdingsTable(pf) {
    const rows = pf.rows.filter(r => r.stats.shares > 0 || r.stats.realized !== 0);

    if (!rows.length) {
      return h('div.card', h('div.empty', h('p', '所有持仓均已清仓')));
    }

    const sorted = rows.slice().sort((a, b) => {
      if (sortKey === 'value') return b.stats.marketValueCNY - a.stats.marketValueCNY;
      if (sortKey === 'pnl') return b.stats.totalPnlCNY - a.stats.totalPnlCNY;
      if (sortKey === 'rate') return b.stats.returnRate - a.stats.returnRate;
      return String(a.stock.code).localeCompare(String(b.stock.code));
    });

    const head = h('thead', h('tr',
      th('标的', sortKey === 'code', () => { sortKey = 'code'; Store.emit(); }),
      th('市场'),
      th('持股', false, null, 'ta-r'),
      th('成本价', false, null, 'ta-r'),
      th('现价', false, null, 'ta-r'),
      th('市值', sortKey === 'value', () => { sortKey = 'value'; Store.emit(); }, 'ta-r'),
      th('浮动盈亏', sortKey === 'pnl', () => { sortKey = 'pnl'; Store.emit(); }, 'ta-r'),
      th('收益率', sortKey === 'rate', () => { sortKey = 'rate'; Store.emit(); }, 'ta-r'),
      th('今日', false, null, 'ta-r'),
      th('', false, null, 'ta-c')
    ));

    const body = h('tbody', ...sorted.map(r => {
      const s = r.stats;
      const stk = r.stock;
      const cur = r.currency;
      const dayColor = UI.trendColor(s.dayChange);

      return h('tr',
        h('td',
          h('div', { style: { display: 'flex', alignItems: 'center', gap: '7px' } },
            h('span', {
              style: {
                fontSize: '9px', fontWeight: '700', padding: '1px 5px', borderRadius: '4px',
                background: 'var(--brand-soft)', color: 'var(--brand-dark)', flexShrink: 0
              }
            }, stk.market),
            h('div', { style: { minWidth: 0 } },
              h('div', { style: { fontSize: '12px', fontWeight: '700' } }, stk.name || stk.code),
              h('div', { style: { fontSize: '9.5px', color: 'var(--ink-4)', fontFamily: 'var(--mono)' } },
                stk.code)
            )
          )
        ),
        h('td', h('span.tag.gray', { style: { fontSize: '9.5px' } },
          (VLStocks.MARKET_MAP[stk.market] || {}).label || stk.market)),
        h('td', { class: 'ta-r' }, num(s.shares, s.shares % 1 === 0 ? 0 : 2)),
        h('td', { class: 'ta-r', style: { color: 'var(--ink-3)' } }, num(s.avgCost, 3)),
        h('td', { class: 'ta-r', style: { fontWeight: '600' } }, num(s.price, 3)),
        h('td', { class: 'ta-r', style: { fontWeight: '700' } }, compact(s.marketValueCNY)),
        h('td', { class: 'ta-r', style: { color: UI.trendColor(s.unrealized), fontWeight: '700' } },
          moneySigned(s.unrealizedCNY)),
        h('td', { class: 'ta-r', style: { color: UI.trendColor(s.unrealized), fontWeight: '700' } },
          signedPct(s.unrealizedRate)),
        h('td', { class: 'ta-r', style: { color: dayColor, fontSize: '11px' } },
          s.dayChange === 0 ? '—' : moneySigned(s.dayChange)),
        h('td', { class: 'ta-c' },
          h('div', { style: { display: 'flex', gap: '1px', justifyContent: 'center' } },
            h('button.icon-btn', {
              style: { width: '24px', height: '24px', fontSize: '12px' },
              title: '交易记录 / 详情',
              onclick: () => showDetail(stk)
            }, '☰'),
            h('button.icon-btn', {
              style: { width: '24px', height: '24px', fontSize: '12px' },
              title: '记录交易',
              onclick: () => addTradeDialog(stk)
            }, '＋'),
            h('button.icon-btn', {
              style: { width: '24px', height: '24px', fontSize: '12px' },
              title: '编辑',
              onclick: () => editStock(stk)
            }, '✎')
          )
        )
      );
    }));

    // 合计行
    body.appendChild(h('tr', { style: { background: '#fbfdff', fontWeight: '700' } },
      h('td', { colspan: '5', style: { fontSize: '11.5px' } }, '合计（人民币折算）'),
      h('td', { class: 'ta-r' }, compact(pf.marketValueCNY)),
      h('td', { class: 'ta-r', style: { color: UI.trendColor(pf.unrealizedCNY) } },
        moneySigned(pf.unrealizedCNY)),
      h('td', { class: 'ta-r', style: { color: UI.trendColor(pf.unrealizedCNY) } },
        signedPct(pf.unrealizedRate)),
      h('td', { class: 'ta-r', style: { color: UI.trendColor(pf.dayChangeCNY) } },
        pf.dayChangeCNY === 0 ? '—' : moneySigned(pf.dayChangeCNY)),
      h('td', '')
    ));

    return h('div.card',
      h('div.card-head',
        h('h3', '持仓明细'),
        h('div.actions',
          h('span.tiny.muted', '点击行首可在详情中管理交易')
        )
      ),
      h('div.table-wrap', { style: { maxHeight: '520px', overflowY: 'auto' } },
        h('table.tbl', head, body)
      ),
      fxFooter()
    );

    function th(label, active, onclick, cls) {
      return h('th' + (cls ? '.' + cls : ''), {
        style: onclick ? { cursor: 'pointer', userSelect: 'none' } : {},
        onclick: onclick || null
      }, label + (active ? ' ↓' : ''));
    }
  }

  function fxFooter() {
    const st = Store.state;
    if (!st.fx) {
      return h('div', {
        style: { padding: '9px 18px', borderTop: '1px solid var(--line-soft)',
                 fontSize: '10px', color: 'var(--ink-4)' }
      }, '汇率尚未加载，外币持仓按 1:1 折算（仅影响折算展示，不影响盈亏计算）');
    }

    const r = st.fx.rates || {};
    const pairs = [['HKD', '港币'], ['USD', '美元'], ['JPY', '日元'], ['TWD', '台币']]
      .filter(([c]) => r[c])
      .map(([c, label]) => `${label} 1 = ¥${(1 / r[c]).toFixed(4)}`);

    return h('div', {
      style: {
        padding: '9px 18px', borderTop: '1px solid var(--line-soft)',
        fontSize: '10px', color: 'var(--ink-4)', display: 'flex', gap: '14px',
        flexWrap: 'wrap', alignItems: 'center'
      }
    },
      h('span', { style: { fontWeight: '600' } }, '实时汇率'),
      ...pairs.map(p => h('span', { style: { fontFamily: 'var(--mono)' } }, p)),
      h('button', {
        style: { marginLeft: 'auto', color: 'var(--brand)', fontSize: '10px' },
        onclick: () => Store.refreshFx(false)
      }, '刷新')
    );
  }

  /* ==================== 盈亏报表 ==================== */

  function pnlView(pf) {
    const wrap = h('div.col', { style: { gap: '14px' } });

    /* 盈亏构成 */
    const realized = pf.realizedCNY;
    const unrealized = pf.unrealizedCNY;

    wrap.appendChild(h('div.card',
      h('div.card-head', h('h3', '盈亏构成')),
      h('div', { style: { padding: '16px 18px' } },
        h('div', { style: { display: 'grid', gridTemplateColumns: 'repeat(4, 1fr)', gap: '14px', marginBottom: '16px' } },
          statBlock('已实现盈亏', moneySigned(realized), UI.trendColor(realized), '卖出 + 分红'),
          statBlock('浮动盈亏', moneySigned(unrealized), UI.trendColor(unrealized), '按最新价'),
          statBlock('累计盈亏', moneySigned(realized + unrealized), UI.trendColor(realized + unrealized), '两者之和'),
          statBlock('累计收益率', signedPct(pf.returnRate), UI.trendColor(pf.totalPnl),
            '收益 ÷ 累计投入')
        ),
        h('div', {
          style: { height: '10px', borderRadius: '99px', background: 'var(--line-soft)',
                   overflow: 'hidden', display: 'flex' }
        },
          barSeg(realized > 0 ? realized : 0, 'var(--ok)'),
          barSeg(unrealized > 0 ? unrealized : 0, 'var(--brand)'),
          barSeg(Math.abs(realized) > 0 && realized < 0 ? Math.abs(realized) : 0, 'var(--danger)'),
          barSeg(Math.abs(unrealized) > 0 && unrealized < 0 ? Math.abs(unrealized) : 0, 'var(--warn)')
        ),
        h('div', { style: { display: 'flex', gap: '16px', marginTop: '10px', flexWrap: 'wrap' } },
          legDot('已实现收益', 'var(--ok)'),
          legDot('浮盈', 'var(--brand)'),
          legDot('已实现亏损', 'var(--danger)'),
          legDot('浮亏', 'var(--warn)')
        )
      )
    ));

    /* 分标的盈亏表 */
    const rows = pf.rows.slice().sort((a, b) => b.stats.totalPnlCNY - a.stats.totalPnlCNY);

    const body = h('tbody', ...rows.map(r => {
      const s = r.stats;
      const stk = r.stock;
      return h('tr',
        h('td',
          h('div', { style: { display: 'flex', alignItems: 'center', gap: '6px' } },
            h('span', {
              style: {
                fontSize: '9px', fontWeight: '700', padding: '1px 5px', borderRadius: '4px',
                background: 'var(--brand-soft)', color: 'var(--brand-dark)'
              }
            }, stk.market),
            h('span', { style: { fontSize: '12px', fontWeight: '600' } }, stk.name || stk.code)
          )
        ),
        h('td', { class: 'ta-r' }, money(s.costCNY)),
        h('td', { class: 'ta-r' }, money(s.marketValueCNY)),
        h('td', { class: 'ta-r', style: { color: UI.trendColor(s.unrealizedCNY) } },
          moneySigned(s.unrealizedCNY)),
        h('td', { class: 'ta-r', style: { color: UI.trendColor(s.realizedCNY) } },
          moneySigned(s.realizedCNY)),
        h('td', { class: 'ta-r' }, s.dividendsCash > 0 ? money(s.dividendsCNY) : '—'),
        h('td', { class: 'ta-r', style: { color: UI.trendColor(s.totalPnlCNY), fontWeight: '700' } },
          moneySigned(s.totalPnlCNY)),
        h('td', { class: 'ta-r', style: { color: UI.trendColor(s.totalPnl), fontWeight: '700' } },
          signedPct(s.returnRate))
      );
    }));

    wrap.appendChild(h('div.card',
      h('div.card-head', h('h3', '分标的盈亏')),
      h('div.table-wrap',
        h('table.tbl',
          h('thead', h('tr',
            h('th', '标的'),
            h('th', { class: 'ta-r' }, '持仓成本'),
            h('th', { class: 'ta-r' }, '当前市值'),
            h('th', { class: 'ta-r' }, '浮动盈亏'),
            h('th', { class: 'ta-r' }, '已实现'),
            h('th', { class: 'ta-r' }, '累计分红'),
            h('th', { class: 'ta-r' }, '合计盈亏'),
            h('th', { class: 'ta-r' }, '收益率')
          )),
          body
        )
      )
    ));

    /* 年度已实现 + 行业分布 */
    const stocks = Store.state.stocks;
    const yearAgg = {};
    for (const s of stocks) {
      for (const y of VLStocks.realizedByYear(s)) {
        if (!yearAgg[y.year]) yearAgg[y.year] = { year: y.year, realized: 0, dividend: 0, buy: 0, sell: 0 };
        yearAgg[y.year].realized += y.realized;
        yearAgg[y.year].dividend += y.dividend;
        yearAgg[y.year].buy += y.buy;
        yearAgg[y.year].sell += y.sell;
      }
    }
    const years = Object.values(yearAgg).sort((a, b) => a.year.localeCompare(b.year));

    const sector = VLStocks.bySector(pf.rows);

    const bottom = h('div', {
      style: { display: 'grid', gridTemplateColumns: 'minmax(0,1fr) minmax(0,1fr)', gap: '14px' }
    });

    /* 年度 */
    const yearCard = h('div.card', h('div.card-head', h('h3', '分年度已实现')));
    if (!years.length) {
      yearCard.appendChild(h('div.empty', { style: { padding: '28px' } }, h('p', '暂无卖出记录')));
    } else {
      yearCard.appendChild(h('div.table-wrap',
        h('table.tbl',
          h('thead', h('tr',
            h('th', '年度'),
            h('th', { class: 'ta-r' }, '买入额'),
            h('th', { class: 'ta-r' }, '卖出额'),
            h('th', { class: 'ta-r' }, '分红'),
            h('th', { class: 'ta-r' }, '已实现盈亏')
          )),
          h('tbody', ...years.map(y =>
            h('tr',
              h('td', { style: { fontWeight: '600' } }, y.year),
              h('td', { class: 'ta-r', style: { color: 'var(--ink-3)' } }, compact(y.buy)),
              h('td', { class: 'ta-r', style: { color: 'var(--ink-3)' } }, compact(y.sell)),
              h('td', { class: 'ta-r' }, y.dividend > 0 ? money(y.dividend) : '—'),
              h('td', { class: 'ta-r', style: { color: UI.trendColor(y.realized), fontWeight: '700' } },
                moneySigned(y.realized))
            )
          ))
        )
      ));
    }

    /* 行业分布 */
    const sectorCard = h('div.card', h('div.card-head', h('h3', '行业分布')));
    if (!sector.length) {
      sectorCard.appendChild(h('div.empty', { style: { padding: '28px' } }, h('p', '暂无持仓')));
    } else {
      const total = sector.reduce((a, s) => a + s.value, 0) || 1;
      sectorCard.appendChild(h('div', { style: { padding: '14px 18px' } },
        ...sector.map((s, i) =>
          h('div', { style: { marginBottom: '11px' } },
            h('div', {
              style: { display: 'flex', justifyContent: 'space-between', fontSize: '11px', marginBottom: '4px' }
            },
              h('span', { style: { color: 'var(--ink-2)', fontWeight: '600' } },
                s.sector + ' (' + s.count + ')'),
              h('span', { style: { fontVariantNumeric: 'tabular-nums' } },
                money(s.value) + ' · ' + (s.value / total * 100).toFixed(1) + '%')
            ),
            UI.progressBar(s.value / total, {
              height: 5,
              color: ['#2f74d0', '#7c5cf0', '#0ea5e9', '#f0a13c', '#12b886', '#e0566e'][i % 6]
            })
          )
        )
      ));
    }

    bottom.appendChild(yearCard);
    bottom.appendChild(sectorCard);
    wrap.appendChild(bottom);

    return wrap;

    function barSeg(v, color) {
      if (!(v > 0)) return null;
      return h('div', {
        style: { flex: v, background: color, height: '100%' }
      });
    }
    function legDot(label, color) {
      return h('span', {
        style: { display: 'flex', alignItems: 'center', gap: '4px', fontSize: '10px', color: 'var(--ink-3)' }
      },
        h('span', { style: { width: '7px', height: '7px', borderRadius: '2px', background: color } }),
        label
      );
    }
  }

  function statBlock(label, value, color, sub) {
    return h('div',
      h('div', { style: { fontSize: '10px', color: 'var(--ink-4)', marginBottom: '3px' } }, label),
      h('div', {
        style: { fontSize: '17px', fontWeight: '700', color, fontVariantNumeric: 'tabular-nums' }
      }, value),
      h('div', { style: { fontSize: '9.5px', color: 'var(--ink-4)', marginTop: '1px' } }, sub)
    );
  }

  /* ==================== 详情 / 交易 ==================== */

  function showDetail(stk) {
    const st = Store.state;
    const cur = VLStocks.marketCurrency(stk.market);
    const q = st.quotes[stk.id];
    const s = VLStocks.replay(stk.trades, q, Store.rateToCNY(cur));

    const trades = (stk.trades || []).slice().sort((a, b) =>
      String(b.date).localeCompare(String(a.date)));

    const body = h('div',
      /* 概览 */
      h('div', {
        style: {
          display: 'grid', gridTemplateColumns: 'repeat(4, 1fr)', gap: '12px',
          padding: '13px', background: 'var(--brand-tint)', borderRadius: '10px', marginBottom: '14px'
        }
      },
        statBlock('持股', num(s.shares, s.shares % 1 === 0 ? 0 : 2), 'var(--ink)', cur),
        statBlock('成本价', num(s.avgCost, 3), 'var(--ink-2)', cur),
        statBlock('现价', num(s.price, 3), 'var(--ink-2)',
          q ? (q.source || '') + (q.time ? ' · ' + new Date(q.time).toLocaleDateString('zh-CN') : '') : '无行情'),
        statBlock('浮动盈亏', moneySigned(s.unrealized), UI.trendColor(s.unrealized),
          signedPct(s.unrealizedRate))
      ),

      /* 交易列表 */
      h('div.row-between', { style: { marginBottom: '9px' } },
        h('div', { style: { fontSize: '12px', fontWeight: '700' } }, `交易记录（${trades.length}）`),
        h('button.btn.btn-primary.btn-sm', {
          onclick: () => { m.close(); addTradeDialog(stk); }
        }, '＋ 记一笔交易')
      ),

      trades.length
        ? h('div', {
            style: { border: '1px solid var(--line)', borderRadius: '9px', maxHeight: '320px', overflowY: 'auto' }
          },
            h('table.tbl',
              h('thead', h('tr',
                h('th', { style: { width: '56px' } }, '类型'),
                h('th', { style: { width: '94px' } }, '日期'),
                h('th', { class: 'ta-r' }, '股数'),
                h('th', { class: 'ta-r' }, '价格'),
                h('th', { class: 'ta-r' }, '金额'),
                h('th', { class: 'ta-r' }, '费用'),
                h('th', '', '备注'),
                h('th', { style: { width: '30px' } }, '')
              )),
              h('tbody', ...trades.map(t => {
                const typeLabel = (VLStocks.TRADE_TYPES.find(x => x.id === t.type) || {}).label || t.type;
                const tone = t.type === 'buy' ? 'var(--brand)' :
                             t.type === 'sell' ? 'var(--warn)' :
                             t.type === 'dividend' ? 'var(--ok)' : 'var(--ink-2)';
                return h('tr',
                  h('td', h('span', { style: { fontSize: '11px', fontWeight: '700', color: tone } }, typeLabel)),
                  h('td', { style: { fontSize: '10.5px' } }, t.date),
                  h('td', { class: 'ta-r' }, num(t.quantity, t.quantity % 1 === 0 ? 0 : 2)),
                  h('td', { class: 'ta-r' }, num(t.price, 3)),
                  h('td', { class: 'ta-r', style: { fontWeight: '600' } },
                    num((Number(t.quantity) || 0) * (Number(t.price) || 0), 2)),
                  h('td', { class: 'ta-r', style: { color: 'var(--ink-4)' } },
                    t.fee ? num(t.fee, 2) : '—'),
                  h('td', { style: { fontSize: '10.5px', color: 'var(--ink-3)' } }, t.note || '—'),
                  h('td', h('button.icon-btn', {
                    style: { width: '22px', height: '22px', fontSize: '11px' },
                    title: '删除',
                    onclick: async () => {
                      const ok = await UI.confirmBox({
                        title: '删除这笔交易？',
                        message: `${t.date} ${typeLabel} ${t.quantity} 股 @ ${t.price}`,
                        okText: '删除'
                      });
                      if (!ok) return;
                      await Store.removeTrade(stk.id, t.id);
                      m.close();
                      showDetail(Store.state.stocks.find(x => x.id === stk.id) || stk);
                    }
                  }, '✕'))
                );
              }))
            )
          )
        : h('div.empty', { style: { padding: '26px' } },
            h('p', '还没有交易记录'),
            h('button.btn.btn-primary.btn-sm.mt-8', {
              onclick: () => { m.close(); addTradeDialog(stk); }
            }, '记第一笔交易')),

      /* 已实现明细 */
      s.realized !== 0 ? h('div.hint-box', { style: { marginTop: '13px' } },
        `已实现盈亏 ${moneySigned(s.realized)}（含卖出与现金分红），累计分红 ${money(s.dividendsCash)}，` +
        `累计费用 ${money(s.feesTotal)}。`
      ) : null
    );

    const m = UI.openModal({
      title: `${stk.name || stk.code} · ${stk.code}`,
      size: 'wide',
      body
    });
  }

  function addTradeDialog(stk) {
    let type = 'buy';

    const typeSeg = h('div.seg', ...VLStocks.TRADE_TYPES.map(t =>
      h('button' + (t.id === type ? '.on' : ''), {
        onclick: () => {
          type = t.id;
          UI.clear(typeSeg);
          VLStocks.TRADE_TYPES.forEach(x =>
            typeSeg.appendChild(h('button' + (type === x.id ? '.on' : ''), {
              onclick: () => {
                type = x.id;
                UI.clear(typeSeg);
                VLStocks.TRADE_TYPES.forEach(y =>
                  typeSeg.appendChild(h('button' + (type === y.id ? '.on' : ''), {
                    onclick: () => { type = y.id; syncLabels(); }, 
                  }, y.label))
                );
                syncLabels();
              }
            }, x.label))
          );
          syncLabels();
        }
      }, t.label)
    ));

    const qtyInput = h('input.input', { placeholder: '100', style: { fontSize: '14px', fontWeight: '600' } });
    const priceInput = h('input.input', { placeholder: '0.00' });
    const feeInput = h('input.input', { placeholder: '0', value: '0' });
    const dateInput = h('input.input', { type: 'date', value: UI.todayStr() });
    const noteInput = h('input.input', { placeholder: '可选' });

    const qtyLabel = h('label');
    const priceLabel = h('label');
    const hintBox = h('div.hint-box');

    function syncLabels() {
      if (type === 'dividend') {
        qtyLabel.textContent = '持股数（按每股派息计算）';
        priceLabel.textContent = '每股派息金额';
        qtyInput.placeholder = '100';
        priceInput.placeholder = '0.50';
        hintBox.textContent = '现金分红：按「股数 × 每股派息」计入已实现收益，不改变持仓成本与股数。';
      } else if (type === 'bonus') {
        qtyLabel.textContent = '送股数量';
        priceLabel.textContent = '价格（送股填 0）';
        qtyInput.placeholder = '10';
        priceInput.placeholder = '0';
        priceInput.value = '0';
        hintBox.textContent = '送股：股数增加但总成本不变，会自动摊薄每股成本。';
      } else {
        qtyLabel.textContent = '股数';
        priceLabel.textContent = '成交价';
        qtyInput.placeholder = '100';
        priceInput.placeholder = '0.00';
        hintBox.textContent = type === 'buy'
          ? '买入：成本 = 股数 × 成交价 + 费用，计入持仓成本。'
          : '卖出：按移动加权平均成本结转，差额计入已实现盈亏。';
      }
    }
    syncLabels();

    const save = h('button.btn.btn-primary', '保存交易');
    const cancel = h('button.btn.btn-ghost', '取消');

    const m = UI.openModal({
      title: `记录交易 · ${stk.name || stk.code}`,
      width: '460px',
      body: h('div',
        h('div.field', h('label', '交易类型'), typeSeg),
        h('div', { style: { display: 'grid', gridTemplateColumns: '1fr 1fr', gap: '0 12px' } },
          h('div.field', qtyLabel, qtyInput),
          h('div.field', priceLabel, priceInput),
          h('div.field', h('label', '费用（佣金/印花税）'), feeInput),
          h('div.field', h('label', '成交日期'), dateInput)
        ),
        h('div.field', h('label', '备注'), noteInput),
        hintBox
      ),
      footer: [cancel, save]
    });

    cancel.addEventListener('click', () => m.close());
    save.addEventListener('click', async () => {
      const qty = parseFloat(qtyInput.value.replace(/[^\d.]/g, ''));
      const price = parseFloat(priceInput.value.replace(/[^\d.]/g, ''));
      const fee = parseFloat(feeInput.value.replace(/[^\d.]/g, '')) || 0;

      if (!isFinite(qty) || qty <= 0) { UI.toast('请输入股数', 'err'); return; }
      if (type !== 'bonus' && (!isFinite(price) || price < 0)) { UI.toast('请输入价格', 'err'); return; }

      await Store.addTrade(stk.id, {
        type,
        date: dateInput.value || UI.todayStr(),
        quantity: qty,
        price: type === 'bonus' ? 0 : price,
        fee,
        note: (noteInput.value || '').trim()
      });
      m.close();
      UI.toast('交易已记录', 'ok');
      Store.refreshQuotes(true);
    });
  }

  /* ==================== 新增 / 编辑持仓 ==================== */

  function editStock(existing) {
    const isEdit = !!existing;
    const draft = existing ? Object.assign({}, existing) : {
      code: '', name: '', market: 'A', sector: '', note: '', trades: []
    };

    const codeInput = h('input.input', {
      value: draft.code, placeholder: '600519 / 00700 / AAPL / 7203 / 2330',
      style: { fontFamily: 'var(--mono)' },
      oninput: e => { draft.code = e.target.value.trim(); }
    });

    const nameInput = h('input.input', {
      value: draft.name, placeholder: '贵州茅台',
      oninput: e => { draft.name = e.target.value.trim(); }
    });

    const marketSel = h('select.select', {
      onchange: e => { draft.market = e.target.value; updateHint(); }
    }, ...VLStocks.MARKETS.map(m =>
      h('option', { value: m.id, selected: draft.market === m.id }, `${m.label}（${m.currency}）`)));

    const sectorInput = h('input.input', {
      value: draft.sector || '', placeholder: '消费 / 科技 / 金融…',
      oninput: e => { draft.sector = e.target.value.trim(); }
    });

    const noteInput = h('input.input', {
      value: draft.note || '', placeholder: '可选',
      oninput: e => { draft.note = e.target.value.trim(); }
    });

    const hint = h('div.tiny.muted', { style: { marginTop: '6px' } });
    function updateHint() {
      const m = VLStocks.MARKET_MAP[draft.market];
      const samples = { A: '600519（沪）· 000001（深）', HK: '00700', US: 'AAPL', JP: '7203（丰田）', TW: '2330（台积电）' };
      hint.textContent = `${m.label} 代码示例：${samples[draft.market]} · 计价货币 ${m.currency}`;
    }
    updateHint();

    const save = h('button.btn.btn-primary', isEdit ? '保存' : '添加');
    const cancel = h('button.btn.btn-ghost', '取消');

    const m = UI.openModal({
      title: isEdit ? '编辑持仓' : '添加持仓',
      width: '470px',
      body: h('div',
        h('div', { style: { display: 'grid', gridTemplateColumns: '1fr 1fr', gap: '0 12px' } },
          h('div.field', h('label', '市场'), marketSel),
          h('div.field', h('label', '股票代码'), codeInput)
        ),
        hint,
        h('div.field', { style: { marginTop: '13px' } }, h('label', '名称（可留空自动获取）'), nameInput),
        h('div', { style: { display: 'grid', gridTemplateColumns: '1fr 1fr', gap: '0 12px' } },
          h('div.field', h('label', '行业 / 板块'), sectorInput),
          h('div.field', h('label', '备注'), noteInput)
        ),
        isEdit ? null : h('div.hint-box',
          '添加后请继续「记一笔交易」录入买入记录，持仓与盈亏才会开始计算。')
      ),
      footer: [cancel, save]
    });

    cancel.addEventListener('click', () => m.close());
    save.addEventListener('click', async () => {
      if (!draft.code) { UI.toast('请填写股票代码', 'err'); return; }
      if (!draft.name) draft.name = draft.code;

      // 简单去重：同市场同代码
      const dup = Store.state.stocks.find(s =>
        s.id !== draft.id && s.market === draft.market &&
        String(s.code).toUpperCase() === String(draft.code).toUpperCase());
      if (dup) { UI.toast('该市场下已存在相同代码的持仓', 'err'); return; }

      await Store.saveStock({
        id: existing ? existing.id : undefined,
        code: draft.code,
        name: draft.name,
        market: draft.market,
        sector: draft.sector || '',
        note: draft.note || '',
        trades: draft.trades || []
      });
      m.close();
      UI.toast(isEdit ? '已保存' : '已添加', 'ok');
      Store.refreshQuotes(true);

      if (!isEdit) {
        const created = Store.state.stocks.find(s =>
          s.market === draft.market && String(s.code).toUpperCase() === String(draft.code).toUpperCase());
        if (created) setTimeout(() => addTradeDialog(created), 260);
      }
    });
  }

  Shell.register('stocks', { render });
})(window);
