import { describe, expect, it } from 'vitest';
import { rowsLeaking } from './helpers/audit-leaks.js';

/** The detector used by the QR tests: it must catch a real leak and ignore digits that merely look like the code. */
describe('audit leak detector', () => {
  const code = '414';

  it('catches the code when it is logged, in any shape', () => {
    const leaks = [
      { newState: { matchCode: '414' } },
      { newState: { matchCode: 414 } },
      { newState: { note: 'typed 414 on the computer' } },
      { newState: { nested: { deeper: ['x', { code: '414' }] } } },
      { oldState: { code: '414.' } },
      { newState: { text: '(414)' } }
    ];
    expect(rowsLeaking(leaks, code)).toEqual([0, 1, 2, 3, 4, 5]);
  });

  it('ignores digits inside ids, timestamps, addresses and longer numbers', () => {
    const clean = [
      { newState: { browser: 'Chrome on Windows' } },
      { newState: { id: 'bd753964-39e1-41aa-8059-d364ef29e836', at: '2026-12-18T01:53:21.414Z' } },
      { newState: { build: 'Chrome 4140', count: 1414, ip: '10.75.63.45' } },
      { newState: {} },
      { oldState: null, newState: null }
    ];
    expect(rowsLeaking(clean, code)).toEqual([]);
  });

  it('tells a leaking row apart from clean ones in a mixed list', () => {
    expect(rowsLeaking([{ newState: {} }, { newState: { matchCode: '414' } }, { newState: { browser: 'Chrome 4141' } }], code)).toEqual([1]);
  });
});
