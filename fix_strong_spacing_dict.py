# -*- coding: utf-8 -*-
"""개역개정_Strong.sdb 잔여 형태소 내부 띄어쓰기 교정 (사전 분할).

형태소가 '아브라함이또이류되'처럼 여러 단어가 붙어 있어 이전 단계에서 못 고른
경우를, 개역개정/개역한글 본문에서 뽑은 단어 사전으로 최장 일치 분할해
공백만 삽입한다. Strong 태그 위치와 본문 글자는 일절 바꾸지 않는다.

대상: 일반 개역개정과 문구가 다른 절에 속한, 공백 없이 붙어 있고 길이 4 이상인
형태소 청크. 전체가 사전에 있는 경우/분할이 완전히 안 되는 경우는 그대로 둔다.
"""
import re
import sqlite3
import sys

sys.path.insert(0, '.')
from fix_strong_spacing import (ASSETS, HTML, TAG, load)

SDB = '개역개정_Strong.sdb'
BDB_KPK = '개역개정.bdb'
BDB_GHK = '개역한글.bdb'

MIN_LEN = 4
MIN_PART = 2
# 1글자지만 단독 명사로 쓰여 띄어쓰기를 살릴 수 있는 것
ONE_CHAR = {'그', '두', '세'}


# 1글자지만 단독 명사·대명사·한정사로 쓰여 띄어쓰기를 살릴 수 있는 것
ONE_CHAR = {'그', '두', '세', '내', '네', '나', '저', '이'}


def build_dict():
    """개역개정·개역한글 두 본문에서만 단어 사전 추출.
    (역본을 추가하면 '내의' 같은 한자어 조각이 생겨 '네아내의'를
    '네아 내의'로 잘못 끊는 오류가 발생했다 — 사전은 작게 유지한다.)"""
    words = set()
    for bdb in ('개역개정.bdb', '개역한글.bdb'):
        for t in load(rf'{ASSETS}/{bdb}').values():
            for w in HTML.sub('', t).split():
                w = w.strip()
                if len(w) >= MIN_PART:
                    words.add(w)
    return words


def segment(s, words, maxlen):
    """최장 일치 분할(백트래킹). 전체 커버 시 부분 리스트, 아니면 None.
    앞에서 긴 단어를 골랐다가 막히면 짧은 것으로 재시도한다."""
    n = len(s)
    memo = {}

    def rec(i):
        if i == n:
            return []
        if i in memo:
            return memo[i]
        lim = min(maxlen, n - i)
        for L in range(lim, 0, -1):
            w = s[i:i + L]
            ok = (L >= MIN_PART and w in words) or (L == 1 and w in ONE_CHAR)
            if not ok:
                continue
            rest = rec(i + L)
            if rest is not None:
                memo[i] = [w] + rest
                return memo[i]
        memo[i] = None
        return None

    parts = rec(0)
    return parts if parts and len(parts) >= 2 else None


# 분할하면 안 되는 조합 (한글 맞춤법상 붙여 쓰는 것들)
NO_SPLIT_PREFIX = ('의',)  # '의사/의자' 오인 방지 + 소유격 조사
NO_SPLIT_END = ('부터', '까지')
NO_SPLIT_HEAD = ('에', '에서', '로', '으로', '에게', '께')


def safe_segment(s, words, maxlen):
    """분할 금지 조합을 피하는 segment."""
    if s.startswith('의'):
        # '의'는 소유격 조사: 나머지가 온전한 단어이면 '의 + 단어'로 띄운다.
        # ('의인을' 같은 형태는 전체가 단어 사전에 있어 앞에서 이미 제외됨)
        if len(s) - 1 >= 3 and s[1:] in words:
            return ['의', s[1:]]
        return None
    if s.endswith(NO_SPLIT_END) and s.startswith(NO_SPLIT_HEAD) and len(s) <= 8:
        return None
    return segment(s, words, maxlen)


def rebuild_pair(m1, c1, m2, c2, words, maxlen, boundary_had_space):
    """인접 형태소 두 개를 합쳐 분할하고 태그를 재배치.
    '현'+'몽하시고' -> '현몽 하시고' (H935는 현몽 뒤, H2472는 하시고 뒤).
    경계가 그대로면: 원래 공백이 있었으면 None, 없었으면 공백 삽입 여부를
    판정(조사로 시작하거나 1글자 조합이면 붙여 쓴다)."""
    s = m1 + m2
    if len(s) < MIN_LEN or s in words:
        return None
    parts = safe_segment(s, words, maxlen)
    if not parts:
        return None
    # 원래 경계와 같음
    if len(parts) == 2 and parts[0] == m1 and parts[1] == m2:
        if boundary_had_space:
            return None  # 바꿀 필요 없음
        # 원래 공백이 없었다면 맞춤법상 띄울지 판정
        pfx = ('에서', '에게', '으로', '처럼', '보다', '부터', '까지',
               '만큼', '대로', '을', '를', '의', '께', '에', '은', '는',
               '이', '가', '의', '도', '만', '와', '과', '로', '나', '며',
               '고', '랑', '조차', '마저', '밖에')
        if len(m1) >= 2 and len(m2) >= 2 and not m2.startswith(pfx):
            return m1 + ''.join(f'<W{c}>' for c in c1) + ' ' \
                + m2 + ''.join(f'<W{c}>' for c in c2)
        return None
    boundary = len(m1)
    pos = 0
    k = None
    for idx, p in enumerate(parts):
        if pos <= boundary - 1 < pos + len(p):
            k = idx
            break
        pos += len(p)
    if k is None:
        return None
    out = []
    for idx, p in enumerate(parts):
        out.append(p)
        if idx == k:
            out.append(''.join(f'<W{c}>' for c in c1))
        if idx == len(parts) - 1:
            out.append(''.join(f'<W{c}>' for c in c2))
        if idx < len(parts) - 1:
            out.append(' ')
    return ''.join(out)


def main(dry_run=True):
    words = build_dict()
    maxlen = max(len(w) for w in words)
    print(f'사전 단어 수: {len(words)} (최장 {maxlen}자)')
    plain_kpk = load(rf'{ASSETS}/{BDB_KPK}')
    path = rf'{ASSETS}/{SDB}'
    con = sqlite3.connect(path)
    rows = list(con.execute('SELECT id, book, chapter, verse, btext FROM Bible'))
    from fix_strong_spacing import split_morphemes
    updates = []
    touched = 0
    samples = []
    for rid, b, c, v, raw in rows:
        p = plain_kpk.get((b, c, v))
        joined = ''.join(m for m, _ in split_morphemes(raw)[1])
        if p is not None and joined and joined in HTML.sub('', p).replace(' ', ''):
            continue  # 개역개정과 일치하는 절은 손대지 않음
        parts = TAG.split(raw)
        # parts[홀수]는 'H6213' 형태 코드 (TAG에 캡처 그룹이 있음)
        items = [('t', p) if i % 2 == 0 else ('c', p)
                 for i, p in enumerate(parts)]
        changed = False

        def core(item):
            return item[0] == 't' and item[1] != '' and \
                not any(ch.isspace() for ch in item[1])

        # 패스 1: 인접 형태소 병합 ('현'+'몽하시고' -> '현몽 하시고')
        merged = []
        i = 0
        n = len(items)
        edge = re.compile(r'^(\s*)(\S+)(\s*)$')

        def cores(idx):
            """items[idx], items[idx+2]의 (전위공백, 핵심, 후위공백) 반환."""
            r = []
            for j in (idx, idx + 2):
                m = edge.match(items[j][1]) if items[j][0] == 't' else None
                if not m or not m.group(2):
                    return None
                r.append((m.group(1), m.group(2), m.group(3)))
            return r

        while i < n:
            if i + 3 < n and items[i + 1][0] == 'c' \
                    and items[i + 3][0] == 'c':
                cs = cores(i)
                if cs:
                    (pre1, m1, post1), (pre2, m2, post2) = cs
                    c1, c2 = items[i + 1][1], items[i + 3][1]
                    pair = rebuild_pair(m1, [c1], m2, [c2], words, maxlen,
                                        bool(post1 or pre2))
                    if pair:
                        # 앞 공백은 첫 형태소 것, 뒤 공백은 둘째 형태소 것
                        merged.append(('t', pre1 + pair + post2))
                        changed = True
                        i += 4
                        continue
            merged.append(items[i])
            i += 1
        items = merged

        # 패스 2: 청크 날부 분할 (앞/뒤 공백은 유지한 채 핵심만 분할)
        out_items = []
        edge = re.compile(r'^(\s*)(\S+)(\s*)$')
        for kind, val in items:
            m = edge.match(val) if kind == 't' else None
            if m:
                core = m.group(2)
                if len(core) >= MIN_LEN and core not in words:
                    seg = safe_segment(core, words, maxlen)
                    if seg:
                        val = m.group(1) + ' '.join(seg) + m.group(3)
                        changed = True
            out_items.append((kind, val))
        if changed:
            new = ''.join(f'<W{v}>' if k == 'c' else v
                          for k, v in out_items)
            updates.append((new, rid))
            touched += 1
            if len(samples) < 8:
                samples.append((b, c, v, new))
    tag_before = sum(len(TAG.findall(t)) for _, _, _, _, t in rows)
    upd = {rid: t for t, rid in updates}
    tag_after = sum(len(TAG.findall(upd.get(rid, t)))
                    for rid, _, _, _, t in rows)
    print(f'교정 절 수: {touched} (전체 {len(rows)})')
    print(f'태그 수: {tag_before} -> {tag_after} (불변: {tag_before == tag_after})')
    for b, c, v, t in samples:
        print(f'\n{b}:{c}:{v}\n  -> {t[:220]}')
    if not dry_run and updates:
        con.executemany('UPDATE Bible SET btext = ? WHERE id = ?', updates)
        con.commit()
        print(f'\n적용 완료: {len(updates)}절')
    con.close()


if __name__ == '__main__':
    dry = '--apply' not in sys.argv
    if dry:
        print('(dry-run: DB를 수정하지 않습니다. --apply 로 적용)\n')
    main(dry_run=dry)
