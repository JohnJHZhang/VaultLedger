/* =========================================================================
 * 预算与提醒：总预算 + 分类预算 + 阈值 + 执行情况
 * ========================================================================= */
(function (global) {
  'use strict';
  const { h, money, pct } = UI;

  function render() {
    const month = Store.state.month || UI.monthKey();
    const statuses = Store.budgetStatus(month);
    const total = statuses.find(s => s.budget.scope === 'total');
    const cats = statuses.filter(s => s.budget.scope === 'category');

    const ms = Store.monthStats(month);
    const now = new Date();
    const isCurrent = month === UI.monthKey();
    const totalDays = new Date(now.getFullYear(), now.getMonth() + 1, 0).getDate();
    const leftDays = isCurrent ? Math.max(1, totalDays - now.getDate() + 1) : 0;

    const wrap = h('div.col', { style: { gap: '14px' } });

    /* 总预算大卡 */
    wrap.appendChild(h('div.card',
      h('div.card-head',
        h('h3', '月度总预算'),
        h('div.actions',
          h('button.btn.btn-ghost.btn-sm', {
            onclick: () => editTotalBudget(total)
          }, total ? '修改' : '设置总预算')
        )
      ),
      total
        ? totalBudgetBody(total, ms, leftDays, isCurrent)
        : h('div.empty',
            h('div.big', '◎'),
            h('p', '还没有设置月度总预算。设置后可以随时看到执行进度、日均可用额度，并在接近上限时收到提醒。'),
            h('button.btn.btn-primary.btn-sm.mt-8', {
              onclick: () => editTotalBudget(null)
            }, '设置总预算')
          )
    ));

    /* 分类预算 */
    const catCard = h('div.card',
      h('div.card-head',
        h('h3', '分类预算'),
        h('div.actions',
          h('button.btn.btn-ghost.btn-sm', {
            onclick: () => editCategoryBudget(null, cats)
          }, '＋ 添加分类预算')
        )
      )
    );

    if (!cats.length) {
      catCard.appendChild(h('div.empty', { style: { padding: '32px' } },
        h('p', '可以为「餐饮」「购物」等分类单独设上限，超支时单独提醒。')));
    } else {
      const grid = h('div', {
        style: { padding: '14px 18px', display: 'grid', gridTemplateColumns: 'repeat(auto-fill, minmax(258px, 1fr))', gap: '12px' }
      });

      cats.forEach(s => {
        const c = Store.parseCategory(s.budget.category);
        const ratio = Math.min(1, s.progress);
        const barColor = s.over ? 'var(--danger)' : s.warned ? 'var(--warn)' : 'var(--brand)';

        grid.appendChild(h('div', {
          style: {
            border: '1px solid ' + (s.over ? '#f6cdd4' : 'var(--line)'),
            borderRadius: '11px', padding: '12px 13px',
            background: s.over ? 'var(--danger-soft)' : '#fff'
          }
        },
          h('div', { style: { display: 'flex', alignItems: 'center', gap: '7px', marginBottom: '8px' } },
            h('span', { style: { fontSize: '14px' } }, Store.CATEGORY_ICON[c.base] || '📌'),
            h('span', { style: { fontSize: '12px', fontWeight: '700', flex: 1 } }, c.base),
            h('button', {
              style: { fontSize: '11px', color: 'var(--ink-4)', padding: '0 3px' },
              title: '编辑',
              onclick: () => editCategoryBudget(s.budget, cats)
            }, '✎'),
            h('button', {
              style: { fontSize: '12px', color: 'var(--ink-4)', padding: '0 3px' },
              title: '删除',
              onclick: async () => {
                const ok = await UI.confirmBox({
                  title: '删除该分类预算？',
                  message: `「${c.base}」的预算上限将被移除`,
                  okText: '删除'
                });
                if (ok) { await Store.deleteBudget(s.budget.id); UI.toast('已删除', 'ok'); }
              }
            }, '✕')
          ),
          h('div', {
            style: { display: 'flex', justifyContent: 'space-between', fontSize: '10.5px', marginBottom: '5px' }
          },
            h('span', { style: { color: 'var(--ink-3)' } }, money(s.spent) + ' / ' + money(s.budget.amount)),
            h('span', {
              style: { fontWeight: '700', color: s.over ? 'var(--danger)' : 'var(--ink-2)' }
            }, Math.round(s.progress * 100) + '%')
          ),
          UI.progressBar(ratio, { height: 6, color: barColor }),
          h('div', {
            style: { fontSize: '10px', color: s.over ? 'var(--danger)' : 'var(--ink-4)', marginTop: '6px' }
          }, s.over
            ? '已超支 ' + money(Math.abs(s.remaining))
            : '剩余 ' + money(s.remaining) + ' · 预警线 ' + Math.round((s.budget.threshold || 0.8) * 100) + '%')
        ));
      });

      catCard.appendChild(grid);
    }
    wrap.appendChild(catCard);

    /* 提醒说明 */
    wrap.appendChild(h('div.card',
      h('div.card-head', h('h3', '提醒设置')),
      h('div', { style: { padding: '16px 18px' } },
        settingRow('预算预警推送',
          '当某笔支出让预算使用率达到阈值时弹出提醒',
          toggle(Store.state.settings.notifyEnabled !== false, async (v) => {
            Store.state.settings.notifyEnabled = v;
            await Store.saveSettings();
            UI.toast(v ? '已开启提醒' : '已关闭提醒', 'ok');
          })
        ),
        h('div.divider'),
        h('div', { style: { fontSize: '10.5px', color: 'var(--ink-4)', lineHeight: '1.8' } },
          '· 预警阈值可在每个预算项中单独设置（默认 80%）',
          h('br'),
          '· 同一预算在同一月份只会提醒一次，避免重复打扰',
          h('br'),
          '· 提醒只在应用运行期间生效，不会后台常驻'
        )
      )
    ));

    return wrap;
  }

  function totalBudgetBody(s, ms, leftDays, isCurrent) {
    const ratio = Math.min(1, s.progress);
    const dayAvg = leftDays > 0 ? s.remaining / leftDays : 0;
    const color = s.over ? 'var(--danger)' : s.warned ? 'var(--warn)' : 'var(--brand)';

    return h('div', { style: { padding: '18px' } },
      h('div', { style: { display: 'flex', alignItems: 'center', gap: '20px', flexWrap: 'wrap' } },
        bigRing(s),
        h('div', { style: { flex: 1, minWidth: '220px' } },
          h('div', {
            style: { display: 'grid', gridTemplateColumns: '1fr 1fr', gap: '12px', marginBottom: '14px' }
          },
            metric('预算总额', money(s.budget.amount), 'var(--ink)'),
            metric('已支出', money(s.spent), s.over ? 'var(--danger)' : 'var(--ink)'),
            metric(s.over ? '已超支' : '剩余可用',
              money(Math.abs(s.remaining)), s.over ? 'var(--danger)' : 'var(--ok)'),
            metric('日均可用', isCurrent ? money(dayAvg) : '—',
              'var(--ink-2)', isCurrent ? `剩余 ${leftDays} 天` : '非当前月份')
          ),
          UI.progressBar(ratio, { height: 8, color })
        )
      ),
      h('div', {
        style: {
          marginTop: '14px', paddingTop: '12px', borderTop: '1px dashed var(--line)',
          fontSize: '10.5px', color: 'var(--ink-4)'
        }
      }, `预警阈值 ${Math.round((s.budget.threshold || 0.8) * 100)}% · 本月已记 ${ms.list.length} 笔`)
    );
  }

  function bigRing(s) {
    const p = Math.max(0, Math.min(1, s.progress));
    const size = 118, thick = 12;
    const r = (size - thick) / 2;
    const C = 2 * Math.PI * r;
    const color = s.over ? 'var(--danger)' : p >= (s.budget.threshold || 0.8) ? 'var(--warn)' : 'var(--brand)';
    const ns = 'http://www.w3.org/2000/svg';

    const svg = document.createElementNS(ns, 'svg');
    svg.setAttribute('width', size); svg.setAttribute('height', size);
    svg.setAttribute('viewBox', `0 0 ${size} ${size}`);

    const bg = document.createElementNS(ns, 'circle');
    bg.setAttribute('cx', size / 2); bg.setAttribute('cy', size / 2); bg.setAttribute('r', r);
    bg.setAttribute('fill', 'none'); bg.setAttribute('stroke', 'var(--line-soft)');
    bg.setAttribute('stroke-width', thick);
    svg.appendChild(bg);

    const arc = document.createElementNS(ns, 'circle');
    arc.setAttribute('cx', size / 2); arc.setAttribute('cy', size / 2); arc.setAttribute('r', r);
    arc.setAttribute('fill', 'none'); arc.setAttribute('stroke', color);
    arc.setAttribute('stroke-width', thick);
    arc.setAttribute('stroke-dasharray', `${C * p} ${C}`);
    arc.setAttribute('stroke-linecap', 'round');
    arc.setAttribute('transform', `rotate(-90 ${size / 2} ${size / 2})`);
    svg.appendChild(arc);

    const t1 = document.createElementNS(ns, 'text');
    t1.setAttribute('x', size / 2); t1.setAttribute('y', size / 2 - 3);
    t1.setAttribute('text-anchor', 'middle');
    t1.setAttribute('font-size', '20');
    t1.setAttribute('font-weight', '700');
    t1.setAttribute('fill', color);
    t1.textContent = Math.round(p * 100) + '%';
    svg.appendChild(t1);

    const t2 = document.createElementNS(ns, 'text');
    t2.setAttribute('x', size / 2); t2.setAttribute('y', size / 2 + 14);
    t2.setAttribute('text-anchor', 'middle');
    t2.setAttribute('font-size', '9.5');
    t2.setAttribute('fill', 'var(--ink-4)');
    t2.textContent = '已使用';
    svg.appendChild(t2);

    return svg;
  }

  function metric(label, value, color, sub) {
    return h('div',
      h('div', { style: { fontSize: '10px', color: 'var(--ink-4)', marginBottom: '2px' } }, label),
      h('div', {
        style: { fontSize: '15px', fontWeight: '700', color: color || 'var(--ink)',
                 fontVariantNumeric: 'tabular-nums' }
      }, value),
      sub ? h('div', { style: { fontSize: '9.5px', color: 'var(--ink-4)', marginTop: '1px' } }, sub) : null
    );
  }

  function settingRow(title, desc, control) {
    return h('div', { style: { display: 'flex', alignItems: 'center', gap: '14px' } },
      h('div', { style: { flex: 1 } },
        h('div', { style: { fontSize: '12px', fontWeight: '600' } }, title),
        h('div', { style: { fontSize: '10.5px', color: 'var(--ink-4)', marginTop: '2px' } }, desc)
      ),
      control
    );
  }

  function toggle(on, onchange) {
    const btn = h('button', {
      style: {
        width: '38px', height: '21px', borderRadius: '99px', position: 'relative',
        background: on ? 'var(--brand)' : '#ccd7e6', transition: 'background .18s', flexShrink: 0
      }
    }, h('span', {
      style: {
        position: 'absolute', top: '2px', left: on ? '19px' : '2px',
        width: '17px', height: '17px', borderRadius: '50%', background: '#fff',
        transition: 'left .18s', boxShadow: '0 1px 3px rgba(0,0,0,.2)'
      }
    }));
    btn.addEventListener('click', () => onchange(!on));
    return btn;
  }

  /* ---------------- 编辑弹层 ---------------- */

  function editTotalBudget(existing) {
    const amtInput = h('input.input', {
      value: existing ? String(existing.budget.amount) : '12000',
      style: { fontSize: '16px', fontWeight: '700' }
    });
    const threshInput = h('input', {
      type: 'range', min: '40', max: '100', step: '5',
      value: String(Math.round((existing ? existing.budget.threshold : 0.8) * 100)),
      style: { width: '100%' }
    });
    const threshLabel = h('span', {
      style: { fontSize: '12px', fontWeight: '700', color: 'var(--brand)' }
    }, (existing ? Math.round((existing.budget.threshold || 0.8) * 100) : 80) + '%');

    threshInput.addEventListener('input', () => {
      threshLabel.textContent = threshInput.value + '%';
    });

    const save = h('button.btn.btn-primary', '保存');
    const cancel = h('button.btn.btn-ghost', '取消');

    const m = UI.openModal({
      title: existing ? '修改月度总预算' : '设置月度总预算',
      width: '420px',
      body: h('div',
        h('div.field', h('label', '预算金额'), amtInput),
        h('div.field', { style: { marginBottom: 0 } },
          h('div.row-between', { style: { marginBottom: '7px' } },
            h('label', { style: { fontSize: '11.5px', fontWeight: '600', color: 'var(--ink-2)' } }, '预警阈值'),
            threshLabel
          ),
          threshInput,
          h('div.tiny.muted', { style: { marginTop: '6px' } },
            '使用量达到该比例时提醒，100% 即超支时提醒')
        )
      ),
      footer: [cancel, save]
    });

    cancel.addEventListener('click', () => m.close());
    save.addEventListener('click', async () => {
      const amt = parseFloat(amtInput.value.replace(/[^\d.]/g, ''));
      if (!isFinite(amt) || amt <= 0) { UI.toast('请输入正确的预算金额', 'err'); return; }
      await Store.saveBudget({
        id: existing ? existing.budget.id : undefined,
        scope: 'total',
        category: '',
        amount: amt,
        threshold: Number(threshInput.value) / 100
      });
      m.close();
      UI.toast('预算已保存', 'ok');
    });
  }

  function editCategoryBudget(existing, allCats) {
    const usedCats = allCats.filter(s => s.budget.id !== (existing && existing.budget.id))
      .map(s => s.budget.category);

    const catSel = h('select.select', {},
      ...Store.CATEGORIES.expense
        .filter(c => !usedCats.includes(c))
        .map(c => h('option', { value: c, selected: existing && existing.budget.category === c },
          Store.CATEGORY_ICON[c] + ' ' + c))
    );

    if (existing && !usedCats.includes(existing.budget.category)) {
      // 已在列表中
    }

    const amtInput = h('input.input', {
      value: existing ? String(existing.budget.amount) : '1000'
    });

    const threshInput = h('input', {
      type: 'range', min: '40', max: '100', step: '5',
      value: String(Math.round((existing ? existing.budget.threshold : 0.85) * 100)),
      style: { width: '100%' }
    });
    const threshLabel = h('span', {
      style: { fontSize: '12px', fontWeight: '700', color: 'var(--brand)' }
    }, (existing ? Math.round((existing.budget.threshold || 0.85) * 100) : 85) + '%');
    threshInput.addEventListener('input', () => { threshLabel.textContent = threshInput.value + '%'; });

    const save = h('button.btn.btn-primary', '保存');
    const cancel = h('button.btn.btn-ghost', '取消');

    const m = UI.openModal({
      title: existing ? '修改分类预算' : '添加分类预算',
      width: '420px',
      body: h('div',
        h('div.field', h('label', '分类'),
          existing
            ? h('div.tag', existing.budget.category)
            : catSel
        ),
        h('div.field', h('label', '预算金额'), amtInput),
        h('div.field', { style: { marginBottom: 0 } },
          h('div.row-between', { style: { marginBottom: '7px' } },
            h('label', { style: { fontSize: '11.5px', fontWeight: '600', color: 'var(--ink-2)' } }, '预警阈值'),
            threshLabel
          ),
          threshInput
        )
      ),
      footer: [cancel, save]
    });

    cancel.addEventListener('click', () => m.close());
    save.addEventListener('click', async () => {
      const amt = parseFloat(amtInput.value.replace(/[^\d.]/g, ''));
      if (!isFinite(amt) || amt <= 0) { UI.toast('请输入正确的预算金额', 'err'); return; }
      const category = existing ? existing.budget.category : catSel.value;
      if (!category) { UI.toast('请选择分类', 'err'); return; }
      await Store.saveBudget({
        id: existing ? existing.budget.id : undefined,
        scope: 'category',
        category,
        amount: amt,
        threshold: Number(threshInput.value) / 100
      });
      m.close();
      UI.toast('预算已保存', 'ok');
    });
  }

  Shell.register('budget', { render });
})(window);
