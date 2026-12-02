# -*- coding: utf-8 -*-
"""개역개정_Strong.sdb 잔여 띄어쓰기 교정 (퍼지 정렬 + 조사 규칙).

이전 복구(fix_strong_spacing.py)로 못 고친 절(일반 개역개정 문구와 다른 절)을
대상으로, Strong 태그는 그대로 두고 띄어쓰기만 한글 맞춤법에 맞게 정리한다.

단계:
1. 개역한글과 일치하면 그쪽 띄어쓰기를 이전한다 (문법상 올바름).
2. 개역개정과 글자 유사도가 충분히 높으면(>=FUZZY_MIN) difflib 정렬로
   띄어쓰기를 이전한다.
3. 그래도 안 되면 조사 규칙으로 판정한다 (조사는 앞말에 붙인다).

태그 수는 절대 변하지 않는다 (재배치만 수행).
"""
import difflib
import re
import sqlite3
import sys

sys.path.insert(0, '.')
from fix_strong_spacing import (ASSETS, HTML, TAG, load, rebuild,
                                nospace_with_flags, split_morphemes)

SDB = '개역개정_Strong.sdb'
BDB_KPK = '개역개정.bdb'
BDB_GHK = '개역한글.bdb'

FUZZY_MIN = 0.90

# 띄어쓰기 없이 앞말에 붙는 조사/어미 (긴 것부터 매칭)
PARTICLES = sorted([
    '에게서', '에서', '에게', '으로', '처럼', '보다', '부터', '까지',
    '만큼', '대로', '이라도', '라도', '이라며', '이라고', '이며', '이고',
    '이든', '이라', '이란', '이랑', '이나', '께서', '조차', '마저',
    '밖에', '께', '은', '는', '이', '가', '을', '를', '에', '의',
    '도', '만', '와', '과', '로', '나', '랑', '며', '고',
], key=len, reverse=True)

# 정렬 기준 텍스트에서 제거할 문장부호
PUNCT = re.compile(r'[,.·‥…!?‼?;:・\'‘’"“”()\[\]{}〈〉〈〉《》〈〉\-—~†\*]')

# 형태소 맨 앞의 조사를 떼어내 띄어쓰기를 살릴 때 쓰는 조사.
# (불명확한 '이/가/은/는/에/와/과/도/만/로' 등은 제외: '이류되' 등을
#  잘라버리는 오류를 막기 위함)
SPLIT_PARTICLES = ['에서', '에게', '으로', '처럼', '보다', '부터', '까지',
                   '만큼', '대로', '을', '를', '께']


def split_leading_particle(morphemes):
    """형태소가 조사로 시작하면 (조사, 나머지)로 쪼갠다. 태그는 나머지 쪽에 남긴다."""
    out = []
    for m, codes in morphemes:
        split = None
        if len(m) >= 3:
            for p in SPLIT_PARTICLES:
                if m.startswith(p) and len(m) - len(p) >= 2:
                    split = (m[:len(p)], m[len(p):])
                    break
        if split:
            out.append((split[0], []))
            out.append((split[1], codes))
        else:
            out.append((m, codes))
    return out


def attach_by_particle(morphemes):
    """형태소 사이에 공백을 넣을지 조사 규칙으로 결정.
    morphemes: [(문자열, [코드...]), ...] -> bool 목록 (해당 형태소 뒤에 공백)"""
    n = len(morphemes)
    result = [True] * (n - 1)
    for i in range(n - 1):
        nxt = morphemes[i + 1][0]
        for p in PARTICLES:
            if nxt == p:
                result[i] = False
                break
        else:
            continue
        # '이'/'가' 등은 다음에 또 다른 조사가 오는 경우도 앞에 계속 붙인다.
        j = i + 1
        while j < n - 1 and not result[j]:
            nxt2 = morphemes[j + 1][0]
            for p in PARTICLES:
                if nxt2 == p:
                    result[j] = False
                    break
            else:
                break
            j += 1
    return result


def fuzzy_rebuild(raw, plain):
    """유사도 정렬로 띄어쓰기 이전. 불가능하면 None."""
    leading, morphemes = split_morphemes(raw)
    concat = ''.join(m for m, _ in morphemes)
    if not concat:
        return None
    tail = HTML.sub('', TAG.split(raw)[-1])
    # 문장부호를 제거한 뒤 정렬해야 쉼표 유무 때문에 정렬이 어긋나
    # 공백이 사라지는 것을 막을 수 있다.
    plain_clean = HTML.sub('', plain)
    plain_clean = PUNCT.sub('', plain_clean)
    plain_ns, flags, offsets = nospace_with_flags(plain_clean)
    if not plain_ns:
        return None
    sm = difflib.SequenceMatcher(None, concat, plain_ns, autojunk=False)
    if sm.real_quick_ratio() < FUZZY_MIN or sm.quick_ratio() < FUZZY_MIN:
        return None
    ratio = sm.ratio()
    if ratio < FUZZY_MIN:
        return None
    # concat 각 글자 -> plain_ns 인덱스 매핑 (equal 블록)
    cmap = {}
    for op, a1, a2, b1, b2 in sm.get_opcodes():
        if op == 'equal':
            for k in range(a2 - a1):
                cmap[a1 + k] = b1 + k
    # 경계 확인: 첫 매핑 글자가 단어 경계에서 시작해야 한다.
    if 0 in cmap:
        off = offsets[cmap[0]]
        if off > 0 and not plain_clean[off - 1].isspace():
            return None
    # 형태소 경계별 공백 판정
    boundaries = []
    pos = 0
    for m, _ in morphemes[:-1]:
        pos += len(m)
        boundaries.append(pos)  # concat 기준, 이 위치 '앞'에 공백 여부
    flags_at = {}
    for i, ch in enumerate(concat):
        if i in cmap:
            flags_at[i] = flags[cmap[i]]
    out = []
    for bi, boundary in enumerate(boundaries):
        # boundary 직전 글자(boundary-1) 뒤에 공백을 넣을지 결정
        if (boundary - 1) in flags_at:
            sp = flags_at[boundary - 1]
        elif boundary in flags_at:
            sp = flags_at[boundary]
        else:
            sp = None  # 미매핑 -> 조사 규칙에 맡김
        boundaries[bi] = (boundary, sp)
    rules = attach_by_particle(morphemes)
    # 출력
    stream = 0
    out = []
    for mi, (m, codes) in enumerate(morphemes):
        for ch in m:
            out.append(ch)
            stream += 1
        if codes:
            out.append(''.join(f'<W{c}>' for c in codes))
        if mi < len(morphemes) - 1:
            boundary, sp = boundaries[mi]
            use_space = sp if sp is not None else (not rules[mi])
            if use_space:
                out.append(' ')
    body = ''.join(out).rstrip()
    prefix = ''.join(f'<W{c}>' for c in leading)
    return prefix + body + tail


def rule_rebuild(raw):
    """조사 규칙만으로 재구성."""
    leading, morphemes = split_morphemes(raw)
    if not morphemes:
        return None
    morphemes = split_leading_particle(morphemes)
    tail = HTML.sub('', TAG.split(raw)[-1])
    rules = attach_by_particle(morphemes)
    out = []
    for mi, (m, codes) in enumerate(morphemes):
        out.append(m)
        if codes:
            out.append(''.join(f'<W{c}>' for c in codes))
        if mi < len(morphemes) - 1 and rules[mi]:
            out.append(' ')
    body = ''.join(out).rstrip()
    prefix = ''.join(f'<W{c}>' for c in leading)
    return prefix + body + tail


def main(dry_run=True):
    plain_kpk = load(rf'{ASSETS}/{BDB_KPK}')
    plain_ghk = load(rf'{ASSETS}/{BDB_GHK}')
    path = rf'{ASSETS}/{SDB}'
    con = sqlite3.connect(path)
    rows = list(con.execute('SELECT id, book, chapter, verse, btext FROM Bible'))
    stats = {'ghk': 0, 'fuzzy': 0, 'rule': 0, 'kept': 0, 'ratios': []}
    updates = []
    samples = {'ghk': [], 'fuzzy': [], 'rule': []}
    for rid, b, c, v, raw in rows:
        p = plain_kpk.get((b, c, v))
        if p is not None and rebuild(raw, p) is not None:
            stats['kept'] += 1  # 이미 복구된 절은 손대지 않음
            continue
        # 1) 개역한글 이전
        pg = plain_ghk.get((b, c, v))
        new = None
        if pg is not None:
            new = rebuild(raw, pg)
            if new is not None:
                stats['ghk'] += 1
                if len(samples['ghk']) < 3:
                    samples['ghk'].append((b, c, v, new))
        # 2) 퍼지 정렬 (개역개정)
        if new is None and p is not None:
            new = fuzzy_rebuild(raw, p)
            if new is not None:
                stats['fuzzy'] += 1
                if len(samples['fuzzy']) < 5:
                    samples['fuzzy'].append((b, c, v, new, p))
        # 3) 조사 규칙
        if new is None:
            new = rule_rebuild(raw)
            if new is not None and new != raw:
                stats['rule'] += 1
                if len(samples['rule']) < 5:
                    samples['rule'].append((b, c, v, new))
            else:
                stats['kept'] += 1
                new = None
        if new is not None:
            updates.append((new, rid))
    tag_before = sum(len(TAG.findall(t)) for _, _, _, _, t in rows)
    # 태그 수 불변 검증
    tag_after = 0
    upd = {rid: t for t, rid in updates}
    for rid, b, c, v, t in rows:
        tag_after += len(TAG.findall(upd.get(rid, t)))
    print(f'{SDB}: 개역한글 이전 {stats["ghk"]}, 퍼지 {stats["fuzzy"]}, '
          f'조사규칙 {stats["rule"]}, 원본유지 {stats["kept"]} '
          f'(전체 {len(rows)})')
    print(f'태그 수: {tag_before} -> {tag_after} (불변: {tag_before == tag_after})')
    for k in ('ghk', 'fuzzy', 'rule'):
        for s in samples[k]:
            print(f'\n[{k}] {s[0]}:{s[1]}:{s[2]}\n  -> {s[3][:200]}')
            if k == 'fuzzy':
                print(f'  기준: {HTML.sub("", s[4])[:200]}')
    if not dry_run and updates:
        con.executemany('UPDATE Bible SET btext = ? WHERE id = ?', updates)
        con.commit()
        print(f'\n적용 완료: {len(updates)}절')
    con.close()
    return stats


if __name__ == '__main__':
    dry = '--apply' not in sys.argv
    if dry:
        print('(dry-run: DB를 수정하지 않습니다. --apply 로 적용)\n')
    main(dry_run=dry)
