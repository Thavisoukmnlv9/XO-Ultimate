"""Check the JSON-line logs written by tests/net_bot.gd for one tools/net_test.sh scenario.

usage: python3 -I tools/net_check.py <scenario> <log_dir>
Exit code 0 = every check passed. Prints one line per check.
"""
import glob
import json
import os
import sys

FAILS = []


def load(path):
    if not os.path.exists(path):
        return []
    out = []
    with open(path) as f:
        for line in f:
            line = line.strip()
            if line:
                try:
                    out.append(json.loads(line))
                except ValueError:
                    pass
    return out


def check(cond, msg):
    print(('   ok   ' if cond else '   FAIL ') + msg)
    if not cond:
        FAILS.append(msg)


def evs(log, ev):
    return [d for d in log if d.get('ev') == ev]


def results(log):
    return evs(log, 'result')


def common(logs):
    for name, log in logs.items():
        check(len(log) > 0, '%s wrote a log' % name)
        check(not evs(log, 'leak'), '%s never received hidden-item data' % name)
        check(not evs(log, 'timeout'), '%s did not time out' % name)
        views = evs(log, 'view')
        if views:
            bad = [v['seq'] for v in views if not v['ok']]
            check(not bad, '%s: board on screen matched the host after all %d batches %s' % (name, len(views), bad[:5] if bad else ''))


def same_results(logs, names, label):
    rs = [[r['board'] for r in results(logs[n])] for n in names]
    check(all(len(r) > 0 for r in rs), '%s: everyone saw a result' % label)
    check(all(r == rs[0] for r in rs), '%s: identical final boards everywhere (%d match(es))' % (label, len(rs[0])))


def seqs_in_order(log, name):
    s = [d['seq'] for d in evs(log, 'batch') if not d.get('resync')]
    ok = True
    prev = None
    for x in s:
        if prev is not None and x != prev + 1 and x != 1 and x > prev:
            ok = False
        prev = x
    check(ok, '%s received every batch in order (%d batches)' % (name, len(s)))


def main():
    scen, d = sys.argv[1], sys.argv[2]
    logs = {os.path.basename(p)[:-6]: load(p) for p in glob.glob(os.path.join(d, '*.jsonl'))}
    if scen == 'match':
        common(logs)
        h, a, s = logs.get('host', []), logs.get('a', []), logs.get('s', [])
        check(any(x.get('ip', '').count('.') == 3 for x in evs(a, 'discovered')), 'player found the room by UDP discovery')
        check(any(x['how'] == 'code' for x in evs(s, 'joining')), 'spectator joined with the room code')
        check([x['seat'] for x in evs(a, 'match_start')][:1] == [2], 'player sits as O')
        check([x['seat'] for x in evs(s, 'match_start')][:1] == [0], 'spectator has no seat')
        check(not evs(s, 'click_cell'), 'spectator never tried to move')
        same_results(logs, ['host', 'a', 's'], 'match + rematch')
        check(len(results(h)) >= 2, 'the rematch was played')
        for n in ('a', 's'):
            seqs_in_order(logs[n], n)
            check(any(x['reason'] == 'THE HOST CLOSED THE ROOM' for x in evs(logs[n], 'ended')), '%s was told the room closed' % n)
    elif scen == 'reconnect':
        common({k: v for k, v in logs.items()})
        h, a1, a2 = logs.get('host', []), logs.get('a1', []), logs.get('a2', [])
        check(any('LOST CONNECTION' in x['text'] for x in evs(h, 'notice')), 'host noticed the crash')
        check(any(x['ev'] == 'joined' for x in a2), 'restarted player got back in with its token')
        check(evs(a2, 'joined') and evs(a1, 'joined') and evs(a2, 'joined')[0]['mid'] == evs(a1, 'joined')[0]['mid'],
              'same member id after rejoining')
        check(any(x['seat'] == 2 and x['seq'] >= 4 for x in evs(a2, 'match_start')), 'rejoined the running match in the same seat')
        check(any('IS BACK' in x['text'] for x in evs(h, 'notice')), 'host announced the return')
        same_results(logs, ['host', 'a2'], 'after reconnecting')
        check(results(h) and results(h)[0]['reason'] != 'disconnect', 'match finished normally, no forfeit')
    elif scen == 'hostcrash':
        a = logs.get('a', [])
        check(not evs(a, 'leak'), 'no leaks')
        check(evs(a, 'link_lost'), 'client noticed the host vanished')
        ended = evs(a, 'ended')
        check(ended and ended[0]['reason'] == 'HOST LEFT - MATCH CANCELLED', 'match cancelled (%s)' % (ended[0]['reason'] if ended else 'none'))
        last = max([x['seq'] for x in evs(a, 'batch')] or [0])
        check(not [x for x in evs(a, 'batch') if x['t'] > ended[0]['t']] if ended else False, 'nothing played after the host was gone (last seq %d)' % last)
        check(not results(a), 'no result recorded for the cancelled match')
    elif scen == 'full':
        reason = lambda n: (evs(logs.get(n, []), 'join_failed') or [{'reason': 'JOINED'}])[0]['reason']
        check(reason('wrong') == 'WRONG PASSWORD', 'wrong password refused (%s)' % reason('wrong'))
        check(reason('none') == 'PASSWORD REQUIRED', 'missing password refused (%s)' % reason('none'))
        check(evs(logs.get('ok', []), 'joined'), 'right password accepted')
        check(reason('late') == 'ROOM IS FULL', 'full room refused (%s)' % reason('late'))
    elif scen == 'tournament':
        common(logs)
        h = logs.get('host', [])
        champ = evs(h, 'champion')
        check(champ, 'the bracket produced a champion')
        n_matches = len(results(h))
        check(n_matches >= 3, '%d matches for 4 players (3 + replays of draws)' % n_matches)
        names = [n for n in logs if n != 'host']
        for n in names:
            cs = [x['champion'] for x in results(logs[n]) if x.get('champion')]
            check(cs and champ and cs[-1] == champ[0]['name'], '%s saw the same champion (%s)' % (n, cs[-1] if cs else '-'))
            check(len(evs(logs[n], 'match_start')) == n_matches, '%s followed every match' % n)
        played = {}
        for n in names + ['host']:
            played[n] = len([x for x in evs(logs[n], 'match_start') if x['seat'] in (1, 2)])
        check(all(v >= 1 for v in played.values()), 'everyone played at least once %s' % played)
    elif scen == 'party8':
        common(logs)
        h = logs.get('host', [])
        humans = ['host', 'a', 'b', 'c']
        check(all(logs.get(n) for n in humans), 'host and three players wrote logs')
        check(any(x['how'] == 'discovery' for x in evs(logs.get('a', []), 'joining')), 'one joined by discovery')
        check(any(x['how'] == 'code' for x in evs(logs.get('b', []), 'joining')), 'one joined with the room code')
        check(any(x['how'] == 'ip' for x in evs(logs.get('c', []), 'joining')), 'one joined by address')
        starts = {n: evs(logs[n], 'match_start') for n in humans}
        check(all(starts[n] and starts[n][0].get('party') and starts[n][0].get('players') == 8 for n in humans), 'all four got an 8-seat party match')
        people = sorted(starts[n][0]['seat'] for n in humans)
        cpus = sorted(starts['host'][0].get('cpu_seats', []))
        check(len(cpus) == 4 and len(set(people)) == 4 and sorted(people + cpus) == list(range(1, 9)), 'four people and four CPU seats fill seats 1-8 exactly (%s / %s)' % (people, cpus))
        check(all(len(starts[n]) == len(starts['host']) for n in humans), 'everyone followed every match (%d)' % len(starts['host']))
        same_results(logs, humans, 'party')
        for n in humans:
            rs = results(logs[n])
            check(rs and all(len(r.get('ranking', [])) == 8 for r in rs), '%s got a full ranking of 8' % n)
            check(len(evs(logs[n], 'click_cell')) > 0, '%s played moves through the real screen' % n)
            seqs_in_order(logs[n], n)
            check(not [b for b in evs(logs[n], 'batch') if b.get('resync')], '%s never needed a resync (deltas only)' % n)
        check(len(results(h)) >= 2, 'the rematch was played')
        rk = [results(logs[n])[0].get('ranking') for n in humans]
        check(all(r == rk[0] for r in rk), 'identical rankings everywhere')
    elif scen == 'partyreconnect':
        common(logs)
        h, a1, a2, b = logs.get('host', []), logs.get('a1', []), logs.get('a2', []), logs.get('b', [])
        check(any('LOST CONNECTION' in x['text'] for x in evs(h, 'notice')), 'host noticed the crash')
        check(any(x['ev'] == 'joined' for x in a2), 'the restarted player got back in with its token')
        check(evs(a2, 'joined') and evs(a1, 'joined') and evs(a2, 'joined')[0]['mid'] == evs(a1, 'joined')[0]['mid'],
              'same member id after rejoining')
        s1 = evs(a1, 'match_start')
        check(any(x['seat'] == evs(a1, 'match_start')[0]['seat'] and x['seq'] >= 3 and x.get('party') for x in evs(a2, 'match_start')),
              'rejoined the running party match in the same seat')
        check(any('IS BACK' in x['text'] for x in evs(h, 'notice')), 'host announced the return')
        check(not any('LEFT' in x['text'] or 'DID NOT COME BACK' in x['text'] for x in evs(h, 'notice')), 'nobody was knocked out')
        same_results(logs, ['host', 'b', 'a2'], 'after reconnecting')
        check(results(h) and results(h)[0]['reason'] != 'disconnect', 'match finished normally')
        check(results(h) and len(results(h)[0].get('ranking', [])) == 4, 'full ranking of 4')
    else:
        print('unknown scenario', scen)
        sys.exit(2)
    sys.exit(1 if FAILS else 0)


main()
