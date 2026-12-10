/* =========================================================================
 * 收支流水：按月翻页、筛选、搜索、编辑、删除
 * ========================================================================= */
(function (global) {
  'use strict';
  const { h, money, relDate, weekday } = UI;

  let filterKind = 'all';
  let keyword = '';

  function render() {
    const st = Store.state;
    const month = st.month || UI.monthKey();

    const all = Store.entriesInMonth(month);
    let list = all;

    if (filterKind !== 'all') list = list.filter(e => e.kind === filterKind);

    const kw = keyword.trim().toLowerCase();
    if (kw) {
      list = list.filter(e => {
        const hay = [e.category, e.note, e.wallet, String(e.amount)].join(' ').toLowerCase();
        return hay.includes(kw);
      });
    }

    const income = Store.sumKind(all, 'income');
    const expense = Store.sumKind(all, 'expense');

    /* 头部：月份切换 + 汇总 */
    const head = h('div.card',
      h('div', {
        style: {
          display: 'flex', alignItems: 'center', gap: '14px',
          padding: '13px 18px', borderBottom: '1px solid var(--line-soft)', flexWrap: 'wrap'
        }
      },
        h('button.icon-btn', {
          title: '上一月',
          onclick: () => { Store.state.month = shiftMonth(month, -1); Store.emit(); }
        }, '‹'),
        h('div', { style: { minWidth: '108px', textAlign: 'center' } },
          h('div', { style: { fontSize: '13px', fontWeight: '700' } }, UI.monthLabel(month)),
          h('div.tiny.muted', `${all.length} 笔记录`)
        ),
        h('button.icon-btn', {
          title: '下一月',
          onclick: () => { Store.state.month = shiftMonth(month, 1); Store.emit(); }
        }, '›'),
        h('button.btn.btn-ghost.btn-sm', {
          onclick: () => { Store.state.month = UI.monthKey(); Store.emit(); }
        }, '本月'),

        h('div', { style: { marginLeft: 'auto', display: 'flex', gap: '16px', alignItems: 'center' } },
          sumChip('收入', money(income), 'var(--ok)'),
          sumChip('支出', money(expense), 'var(--danger)'),
          sumChip('结余', money(income - expense), income - expense >= 0 ? 'var(--brand)' : 'var(--danger)')
        )
      ),
      /* 筛选行 */
      h('div', {
        style: {
          display: 'flex', alignItems: 'center', gap: '10px',
          padding: '11px 18px', flexWrap: 'wrap'
        }
      },
        h('div.seg',
          segItem('全部', filterKind === 'all', 'all'),
          segItem('支出', filterKind === 'expense', 'expense'),
          segItem('收入', filterKind === 'income', 'income')
        ),
        h('div.search-box', { style: { marginLeft: 'auto' } },
          h('span.ic', '⌕'),
          h('input', {
            placeholder: '搜索分类 / 备注 / 金额 / 账户',
            value: keyword,
            oninput: (e) => {
              keyword = e.target.value;
              debouncedSearch();
            }
          })
        ),
        h('button.btn.btn-primary.btn-sm', {
          onclick: () => { Store.state.route = 'entry'; Store.emit(); }
        }, '＋ 记一笔')
      )
    );

    const debouncedSearch = UI.debounce(() => Store.emit(), 240);

    /* 列表 */
    const body = h('div.card', { style: { marginTop: '14px' } });

    if (!list.length) {
      body.appendChild(h('div.empty',
        h('div.big', '☰'),
        h('p', keyword ? `没有匹配「${keyword}」的记录` : '这个月还没有记录')
      ));
    } else {
      // 按日分组
      const byDay = {};
      for (const e of list) {
        (byDay[e.date] = byDay[e.date] || []).push(e);
      }
      const days = Object.keys(byDay).sort((a, b) => b.localeCompare(a));

      for (const day of days) {
        const dayList = byDay[day];
        const dayExp = Store.sumKind(dayList, 'expense');
        const dayInc = Store.sumKind(dayList, 'income');

        body.appendChild(h('div', {
          style: {
            display: 'flex', alignItems: 'center', gap: '8px',
            padding: '8px 18px', background: '#fbfdff',
            borderTop: '1px solid var(--line-soft)', borderBottom: '1px solid var(--line-soft)'
          }
        },
          h('span', {
            style: { fontSize: '11.5px', fontWeight: '700', color: 'var(--ink-2)' }
          }, relDate(day)),
          h('span', { style: { fontSize: '10px', color: 'var(--ink-4)' } }, weekday(day) + ' · ' + day),
          h('span', {
            style: { marginLeft: 'auto', fontSize: '10.5px', color: 'var(--ink-4)', display: 'flex', gap: '10px' }
          },
            dayInc > 0 ? h('span', { style: { color: 'var(--ok)' } }, '+' + money(dayInc)) : null,
            dayExp > 0 ? h('span', { style: { color: 'var(--danger)' } }, '-' + money(dayExp)) : null
          )
        ));

        for (const e of dayList) {
          body.appendChild(entryRow(e));
        }
      }
    }

    return h('div', { style: { display: 'flex', flexDirection: 'column' } }, head, body);
  }

  function segItem(label, on, val) {
    return h('button' + (on ? '.on' : ''), {
      onclick: () => { filterKind = val; Store.emit(); }
    }, label);
  }

  function sumChip(label, value, color) {
    return h('div', { style: { textAlign: 'right' } },
      h('div', { style: { fontSize: '9.5px', color: 'var(--ink-4)' } }, label),
      h('div', {
        style: { fontSize: '13px', fontWeight: '700', color, fontVariantNumeric: 'tabular-nums' }
      }, value)
    );
  }

  function shiftMonth(key, delta) {
    const [y, m] = key.split('-').map(Number);
    const d = new Date(y, m - 1 + delta, 1);
    return `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}`;
  }

  function entryRow(e) {
    const c = Store.parseCategory(e.category);
    const isInc = e.kind === 'income';

    return h('div', {
      style: {
        display: 'flex', alignItems: 'center', gap: '11px',
        padding: '10px 18px', borderBottom: '1px solid var(--line-soft)',
        cursor: 'pointer', transition: 'background .12s'
      },
      onmouseenter: (ev) => { ev.currentTarget.style.background = 'var(--brand-tint)'; },
      onmouseleave: (ev) => { ev.currentTarget.style.background = ''; },
      onclick: () => editEntry(e)
    },
      h('div', {
        style: {
          width: '32px', height: '32px', borderRadius: '9px', flexShrink: 0,
          background: isInc ? 'var(--ok-soft)' : 'var(--brand-soft)',
          display: 'flex', alignItems: 'center', justifyContent: 'center', fontSize: '15px'
        }
      }, Store.CATEGORY_ICON[c.base] || '📌'),
      h('div', { style: { flex: 1, minWidth: 0 } },
        h('div', {
          style: { fontSize: '12.5px', fontWeight: '600', display: 'flex', alignItems: 'center', gap: '6px' }
        },
          h('span.ellipsis', c.base),
          c.detail ? h('span.tag.gray', { style: { fontSize: '9.5px' } }, c.detail) : null
        ),
        h('div', {
          style: { fontSize: '10.5px', color: 'var(--ink-4)', marginTop: '2px' }
        }, [e.note, e.wallet].filter(Boolean).join(' · ') || '—')
      ),
      h('div', {
        style: {
          fontSize: '13px', fontWeight: '700', fontVariantNumeric: 'tabular-nums',
          color: isInc ? 'var(--ok)' : 'var(--ink)'
        }
      }, (isInc ? '+' : '-') + money(e.amount)),
      h('button.icon-btn', {
        style: { width: '24px', height: '24px', fontSize: '12px' },
        title: '删除',
        onclick: (ev) => {
          ev.stopPropagation();
          delEntry(e);
        }
      }, '✕')
    );
  }

  async function delEntry(e) {
    const ok = await UI.confirmBox({
      title: '删除这笔记录？',
      message: `${e.date} · ${e.category} · ${money(e.amount)}`,
      detail: '删除后无法恢复。',
      okText: '删除'
    });
    if (!ok) return;
    await Store.deleteEntry(e.id);
    UI.toast('已删除', 'ok');
  }

  function editEntry(e) {
    const draft = Object.assign({}, e);
    const cats = Store.CATEGORIES[draft.kind];

    const amtInput = h('input.input', {
      value: String(draft.amount),
      style: { fontSize: '18px', fontWeight: '700' },
      oninput: (ev) => {
        const v = parseFloat(ev.target.value.replace(/[^\d.]/g, ''));
        draft.amount = isFinite(v) ? v : 0;
      }
    });

    const catSel = h('select.select', {
      onchange: (ev) => { draft.category = ev.target.value; }
    }, ...cats.map(c => h('option', { value: c, selected: c === draft.category }, c)));

    const walSel = h('select.select', {
      onchange: (ev) => { draft.wallet = ev.target.value; }
    }, ...Store.CATEGORIES.wallets.map(w =>
      h('option', { value: w, selected: w === draft.wallet }, w)
    ));

    const noteInput = h('input.input', {
      value: draft.note || '',
      oninput: (ev) => { draft.note = ev.target.value; }
    });

    const dateInput = h('input.input', {
      type: 'date',
      value: draft.date,
      onchange: (ev) => { draft.date = ev.target.value; }
    });

    const kindSeg = h('div.seg',
      h('button' + (draft.kind === 'expense' ? '.on' : ''), {
        onclick: () => {
          draft.kind = 'expense';
          if (!Store.CATEGORIES.expense.includes(draft.category)) draft.category = '其他支出';
          Store.emit();
          m.close();
          editEntry(draft);
        }
      }, '支出'),
      h('button' + (draft.kind === 'income' ? '.on' : ''), {
        onclick: () => {
          draft.kind = 'income';
          if (!Store.CATEGORIES.income.includes(draft.category)) draft.category = '其他收入';
          Store.emit();
          m.close();
          editEntry(draft);
        }
      }, '收入')
    );

    const saveBtn = h('button.btn.btn-primary', '保存');
    const cancelBtn = h('button.btn.btn-ghost', '取消');

    const m = UI.openModal({
      title: '编辑记录',
      width: '440px',
      body: h('div',
        h('div.row.mb-12', kindSeg),
        h('div.field', h('label', '金额'), amtInput),
        h('div.field', h('label', '分类'), catSel),
        h('div.field', h('label', '账户'), walSel),
        h('div.field', h('label', '日期'), dateInput),
        h('div.field', { style: { marginBottom: 0 } }, h('label', '备注'), noteInput)
      ),
      footer: [cancelBtn, saveBtn]
    });

    cancelBtn.addEventListener('click', () => m.close());
    saveBtn.addEventListener('click', async () => {
      if (!(draft.amount > 0)) { UI.toast('金额必须大于 0', 'err'); return; }
      await Store.saveEntry(draft);
      m.close();
      UI.toast('已保存', 'ok');
    });
  }

  Shell.register('ledger', { render });
})(window);
