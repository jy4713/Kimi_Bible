# -*- coding: utf-8 -*-
"""스트롱 성경(.sdb) 띄어쓰기 복구 스크립트.

원본 .sdb는 형태소 단위로 쪼개져 있어 '그 때 에'처럼 표시된다.
짝이 되는 일반 성경(.bdb)의 올바른 띄어쓰기를 기준으로, 형태소를 글자 단위로
정렬해 태그(<WHxxx>/<WGxxx>) 위치를 옮겨 '그때에'처럼 복구한다.

- 복구 가능: 형태소를 공백 없이 이어붙인 문자열이 일반 성경(HTML 제거, 공백
  제거)의 부분 문자열인 절. (표제어가 붙은 시편 등도 부분 문자열 매칭으로 처리)
- 복구 불가(문구 자체가 다른 절): 원본 유지.
"""
import re
import shutil
import sqlite3
import sys

TAG = re.compile(r'<W([HG]\d+)>')
HTML = re.compile(r'<[^>]+>')
ASSETS = r'bible_app/assets/bible'

PAIRS = [
    ('개역개정_Strong.sdb', '개역개정.bdb'),
    ('개역한글_Strong.sdb', '개역한글.bdb'),
    ('KJV_Strong.sdb', 'KJV1769.bdb'),
]


def load(path):
    con = sqlite3.connect(path)
    rows = {(b, c, v): t for b, c, v, t in con.execute(
        'SELECT book, chapter, verse, btext FROM Bible')}
    con.close()
    return rows


def split_morphemes(raw):
    """태그 위치로 쪼개 (선행태그들, [(비공백문자열, [코드...])])를 만든다.
    연속 태그의 빈 형태소는 코드를 앞 형태소 목록에 합치고, 절 맨 앞의 빈
    형태소는 선행 태그로 돌려 태그가 모두 보존 되도록 한다."""
    parts = TAG.split(raw)
    morphemes = []  # (chars, [codes])
    leading = []  # 절 선행 태그들
    for i in range(0, len(parts) - 1, 2):
        chars = HTML.sub('', parts[i])
        code = parts[i + 1]
        chars_nospace = re.sub(r'\s+', '', chars)
        if not chars_nospace:
            if morphemes:
                w, codes = morphemes[-1]
                codes.append(code)
            else:
                leading.append(code)
            continue
        morphemes.append((chars_nospace, [code]))
    return leading, morphemes


def nospace_with_flags(text):
    """문자열을 공백 없는 글자 나열 + '글자 뒤에 공백이 있었는지' 플래그 +
    각 글자의 원문 오프셋으로 변환."""
    chars, flags, offsets = [], [], []
    n = len(text)
    for i, ch in enumerate(text):
        if ch.isspace():
            continue
        chars.append(ch)
        offsets.append(i)
        j = i + 1
        has_space = False
        while j < n and text[j].isspace():
            has_space = True
            j += 1
        flags.append(has_space)
    return ''.join(chars), flags, offsets


def rebuild(raw, plain):
    """복구된 btext를 반환하거나, 불가능하면 None."""
    leading, morphemes = split_morphemes(raw)
    concat = ''.join(m for m, _ in morphemes)
    if concat == '':
        return None
    # 마지막 태그 뒤의 꼬리(문장부호 등)는 원문 그대로 보존한다.
    tail = HTML.sub('', TAG.split(raw)[-1])
    plain_clean = HTML.sub('', plain)
    plain_ns, flags, offsets = nospace_with_flags(plain_clean)
    idx = plain_ns.find(concat)
    if idx < 0:
        return None
    end = idx + len(concat)
    # 경계 확인: 절 시작이 단어 경계(문장 시작 또는 공백 다음)여야 한다.
    off = offsets[idx]
    if off > 0 and not plain_clean[off - 1].isspace():
        return None

    # 각 형태소의 스트림(plain 기준) 구간 [start, end) 계산
    ranges = []
    pos = idx
    for m, codes in morphemes:
        ranges.append((pos, pos + len(m), codes))
        pos += len(m)

    # 원문을 walk하면서 구간 내 글자만 출력하고, 형태소 마지막 글자 뒤에 태그 삽입
    out = []
    stream = -1
    tag_after = {}  # stream pos -> 태그 문자열
    for s, e, codes in ranges:
        if codes:
            tag_after[e - 1] = ''.join(f'<W{c}>' for c in codes)
    for ch in plain_clean:
        if ch.isspace():
            continue
        stream += 1
        if stream < idx or stream >= end:
            continue
        out.append(ch)
        tag = tag_after.get(stream)
        if tag:
            out.append(tag)
        if flags[stream]:
            out.append(' ')
    return ''.join(out).rstrip() + tail if not leading else \
        ''.join(f'<W{c}>' for c in leading) + ''.join(out).rstrip() + tail


def fix_pair(sdb_name, bdb_name, dry_run=False):
    sdb_path = rf'{ASSETS}/{sdb_name}'
    plain = load(rf'{ASSETS}/{bdb_name}')
    con = sqlite3.connect(sdb_path)
    rows = list(con.execute('SELECT id, book, chapter, verse, btext FROM Bible'))
    fixed = kept = 0
    updates = []
    for rid, b, c, v, raw in rows:
        p = plain.get((b, c, v))
        if p is None:
            kept += 1
            continue
        new = rebuild(raw, p)
        if new is None or new == raw:
            kept += 1
            continue
        fixed += 1
        updates.append((new, rid))
    print(f'{sdb_name}: 복구 {fixed} / 원본유지 {kept} (전체 {len(rows)})')
    if not dry_run and updates:
        con.executemany('UPDATE Bible SET btext = ? WHERE id = ?', updates)
        con.commit()
    con.close()
    return fixed, kept


if __name__ == '__main__':
    dry = '--dry-run' in sys.argv
    if dry:
        print('(dry-run: DB를 수정하지 않습니다)')
    total_f = 0
    for sdb, bdb in PAIRS:
        f, k = fix_pair(sdb, bdb, dry_run=dry)
        total_f += f
    print(f'합계 복구 절: {total_f}')
