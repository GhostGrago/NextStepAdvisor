"""NSA 0.8.1 offline review for Forever combat log v22."""
import csv, re, json, time, sys, os, webbrowser
from pathlib import Path
from datetime import datetime
from collections import Counter,defaultdict
from html import escape
ROOT=Path(__file__).resolve().parent
GAME=Path(os.environ.get("NSA_GAME_DIR",str(Path(os.getenv("ProgramFiles(x86)","C:/Program Files (x86)"))/"World of Warcraft/_forever_"))).expanduser()
CLASS=dict(zip(range(1482,1492), "MAGE UNKNOWN DRUID HUNTER PALADIN PRIEST ROGUE SHAMAN WARLOCK WARRIOR".split()))
RANGES={"HUNTER":"自动射击 猛禽一击","MAGE":"寒冰箭 火球术","WARLOCK":"暗影箭 腐蚀术","ROGUE":"邪恶攻击 背刺","WARRIOR":"英勇打击 撕裂","PRIEST":"惩击 快速治疗","SHAMAN":"闪电箭 治疗波","PALADIN":"审判 圣光术","DRUID":"愤怒 回春术"}

ADD=GAME/'Interface/AddOns'
LOG=GAME/'Logs'
def read(p):return p.read_text(encoding='utf-8-sig',errors='replace') if p.exists() else ''
nodes={}
for line in read(ADD/'Polestar/Talents/Builds.lua').splitlines():
    if line.startswith('T.Register("'): cls=line.split('"')[1]
    if re.match(r'^N\d+\|',line):
        a=line.split('|')
        if len(a)>=8:nodes[a[0][1:]]=(cls,int(a[4]),a[7])
items=dict(re.findall(r'\[(\d+)\]="([^"]+)"',read(ADD/'ForeverLevelingBiS/Data/Names_zhCN.lua').split('quest = {')[0]))
def stamp(s):return datetime.strptime(s.split('.')[0],'%m/%d/%Y %H:%M:%S')
def parse(path):
    fight=None
    zone=''
    with path.open(encoding='utf-8-sig',errors='replace') as f:
        for line in f:
            if not line.endswith('\n'):continue
            t,_,v=line.partition('  ')
            if not v:continue
            if v.startswith('COMBAT_LOG_VERSION'):fight=None;continue
            ev=v.split(',',1)[0]
            if ev=='ZONE_CHANGE':
                z=next(csv.reader([v]))
                zone=z[2] if len(z)>2 else ''
            if ev=='ENCOUNTER_START':
                r=next(csv.reader([v]))
                if len(r)<5:
                    fight=None;continue
                fight=dict(start=t,id=r[1],name=r[2],zone=zone,diff=r[3],size=r[4])
                info={}; amounts=defaultdict(Counter); boss=defaultdict(Counter); casts=defaultdict(Counter)
                heals=defaultdict(Counter);taken=Counter();interrupt=Counter();dispel=Counter();jobs={};mine=set();fails=defaultdict(Counter);injury=defaultdict(list);recap=defaultdict(list);deaths=Counter();owner={};names={};ticks=defaultdict(list);bad=0
                continue
            if not fight:continue
            if ev=='ENCOUNTER_END':
                r=next(csv.reader([v]))
                if len(r)<6 or r[1]!=fight['id']:continue
                dur=int(r[6])/1000 if len(r)>6 and r[6].isdigit() else (stamp(t)-stamp(fight['start'])).total_seconds()
                if dur<=0:
                    fight=None;continue
                players=[]
                for k in set(info)|{x for x in names if x.startswith('Player-')}:
                    if k not in info and not (amounts[k] or casts[k] or heals[k] or taken[k] or interrupt[k] or dispel[k]):continue
                    raw=info.get(k,'')
                    tree=[0]*3;tal={};job=jobs.get(k,'未知')
                    for node,rank in re.findall(r'\((\d+),\d+,(\d+)\)',raw.split(']')[0]):
                        if node in nodes:
                            job,branch,label=nodes[node]
                            if 1<=branch<=3:tree[branch-1]+=int(rank)
                            tal[label]=int(rank)
                    if job=='未知' and casts[k]['自动射击']:job='HUNTER'
                    gear=[items.get(x,'物品 #'+x) for x in re.findall(r'\((\d+),\d+,\(',raw) if x!='0']
                    pets=[p for p,u in owner.items() if u==k]
                    total=amounts[k].copy();direct=boss[k].copy()
                    for p in pets:
                        total['宠物']+=sum(amounts[p].values());direct['宠物']+=sum(boss[p].values())
                    effective=heals[k].copy()
                    for pet in pets:effective.update(heals[pet])
                    seq=ticks[k]
                    gaps=[x.split()[1][:8]+' → '+y.split()[1][:8] for x,y in zip(seq,seq[1:]) if (stamp(y)-stamp(x)).total_seconds()>20]
                    players.append(dict(heal=sum(effective.values()),heals=effective,taken=taken[k],interrupt=sum(interrupt[u] for u in [k]+pets),dispel=dispel[k],guid=k,self=k in mine,fails=fails[k],recap=recap[k],name=names.get(k,k),job=job,tree=tree,tal=tal,gear=gear,total=sum(total.values()),boss=sum(direct.values()),skills=total,casts=casts[k],death=deaths[k],ticks=len(seq),sting=direct['毒蛇钉刺'],gaps=gaps))
                fight.update(kill=r[5]=='1',dur=dur,players=sorted(players,key=lambda p:(-p['total'],p['name'])),bad=bad,source=path.name)
                yield fight
                fight=None;continue
            if ev not in ('SPELL_HEAL','SPELL_PERIODIC_HEAL','SPELL_INTERRUPT','SPELL_DISPEL','SPELL_CAST_FAILED','COMBATANT_INFO','SPELL_CAST_SUCCESS','UNIT_DIED','SPELL_DAMAGE','SPELL_PERIODIC_DAMAGE','SWING_DAMAGE','RANGE_DAMAGE','SPELL_SUMMON'):continue
            try:
                r=next(csv.reader([v]));k=r[1]
                if ev=='COMBATANT_INFO':
                    info[k]=v
                    if len(r)>25 and r[25].isdigit():jobs[k]=CLASS.get(int(r[25]),'未知')
                    continue
                names[k]=r[2];names[r[5]]=r[6]
                if k.startswith('Player-') and int(r[3],0)&1:mine.add(k)
                if ev=='SPELL_INTERRUPT':interrupt[k]+=1;continue
                if ev=='SPELL_DISPEL':dispel[k]+=1;continue
                if ev in ('SPELL_HEAL','SPELL_PERIODIC_HEAL'):
                    i=31 if len(r)>30 else 12
                    if r[5].startswith(('Player-','Pet-')):
                        heals[k][r[10]]+=max(0,int(r[i])-max(0,int(r[i+2])))
                    continue
                if ev=='SPELL_CAST_FAILED':
                    fails[k][r[-1]]+=1
                    continue
                if ev=='UNIT_DIED':
                    dst=r[5];deaths[dst]+=1
                    if dst.startswith('Player-'):
                        hits=[x.split()[1][:8]+' '+msg for x,msg in injury[dst] if 0<=(stamp(t)-stamp(x)).total_seconds()<=10]
                        recap[dst].append((t.split()[1][:8],'；'.join(hits) or '无匹配伤害'))
                        injury[dst]=[]
                    continue
                if ev=='SPELL_SUMMON':
                    if k.startswith('Player-') and r[5].startswith(('Pet-','Creature-')):owner[r[5]]=k
                    continue
                if ev=='SPELL_CAST_SUCCESS':
                    casts[k][r[10]]+=1
                    if k.startswith(('Pet-','Creature-')) and len(r)>13 and r[12]==k and r[13].startswith('Player-'):owner[k]=r[13]
                    continue
                swing=ev=='SWING_DAMAGE'
                s='近战' if swing else r[10]
                i=(9 if swing else 12)+(19 if len(r)>30 else 0)
                dmg=max(0,int(r[i])-max(0,int(r[i+2])))
                if r[5].startswith('Player-'):
                    taken[r[5]]+=dmg
                    bucket=injury[r[5]]
                    bucket.append((t,r[2]+' / '+s+' '+r[i]))
                    del bucket[:-5]
                if not r[5].startswith('Creature-'):continue
                amounts[k][s]+=dmg
                if r[6]==fight['name']:
                    boss[k][s]+=dmg
                    if ev=='SPELL_PERIODIC_DAMAGE' and s=='毒蛇钉刺':ticks[k].append(t)
            except (ValueError,IndexError,csv.Error):bad+=1
def e(v):return escape(str(v))
def table(headers,rows):
    return '<div><table><thead><tr>'+''.join('<th>'+e(x)+'</th>' for x in headers.split())+'</tr></thead><tbody>'+''.join('<tr>'+''.join('<td>'+e(x)+'</td>' for x in row)+'</tr>' for row in rows)+'</tbody></table></div>'
def files():
    return list((GAME/'WTF/Account').glob('*/*/*/SavedVariables/NextStepAdvisor.lua'))
def probes():
    result=defaultdict(list)
    for f in files():
        for line in re.findall(r'"((?:NSA77|NSA80\|[A-Z]+)\|Player-[\dA-Fa-f-]+(?:\|\d+){16})"',read(f)):
            parts=line.split('|')
            job=parts.pop(1) if parts[0]=='NSA80' else 'HUNTER'
            _,guid,*vals=parts
            ident,start,end,*samples=map(int,vals)
            result[str(ident)].append((guid,start,end,samples,job))
    return result
def epoch(s):
    from datetime import timedelta,timezone
    z=re.search(r'\.\d+([+-]\d{1,2})(?::?(\d\d))?$',s)
    dt=stamp(s)
    if z:
        mins=int(z[1])*60+(-1 if z[1][0]=='-' else 1)*int(z[2] or 0)
        if abs(mins)<1440:dt=dt.replace(tzinfo=timezone(timedelta(minutes=mins)))
    return dt.timestamp()
def field(a,index):
    out=[]
    for guid,start,end,vals,job in index.get(a['id'],[]):
        if abs(start-epoch(a['start']))>8 or abs(end-start-a['dur'])>10:continue
        who=next((p['name'] for p in a['players'] if p.get('guid')==guid),None)
        if not who:continue
        n,changes,errors,*pairs=vals
        out.append(f'<h3>现场采样 / {e(who)}</h3><p>{n} 次 · 目标变更 {changes} 次 · 异常样本 {errors} 次</p>')
        rows=[]
        for title,x,y in zip(['移动','主资源低于20%','有选中目标']+[x+'射程内' for x in RANGES.get(job,'技能A 技能B').split()],pairs[::2],pairs[1::2]):
            rows.append([title,f'{100*x/y:.1f}%' if y else '未知',x if y else '—',y])
        out.append(table('状态 占比 符合次数 有效样本',rows))
        out.append('<p>每秒抽样，不等于实战损失。射程仅统计技能对应的可读敌方或友方目标，未区分过近、过远及免疫。</p>')
    return ''.join(out) or '<p>未匹配到现场采样。旧战斗不会补造数据；新战斗结束后 /reload 再更新报告。</p>'
def insights(a):
    h=[]
    for p in a['players']:
        if not p.get('self'):continue
        h.append('<h3>个人复盘 / '+e(p['name'])+'</h3>')
        if p['fails']:
            h.append(table('失败原因 尝试次数',sorted(p['fails'].items(),key=lambda x:-x[1])))
            h.append('<p>重复按键也会产生失败尝试，不代表损失了同等次数的施法。</p>')
        if p['job'] in RANGES:
            same=[x for x in a['players'] if x['job']==p['job'] and x is not p]
            matched=[x for x in same if p['tal'] and x['tree']==p['tree']]
            if same:
                group=[p]+(matched or same)
                h.append('<h3>'+('同职业同天赋点数' if matched else '同职业（可能不同定位）')+' · 常用技能次数</h3>')
                counts=Counter()
                for x in group:counts.update(x['casts'])
                skills=[x for x,_ in counts.most_common(10)]
                h.append(table('角色 '+' '.join(str(i+1) for i in range(len(skills))),[[x['name']]+[x['casts'].get(k,0) for k in skills] for x in group]))
                h.append('<p>'+e(' · '.join(str(i+1)+' '+k for i,k in enumerate(skills)))+'</p>')
        if p['job']=='HUNTER':
            peers=[q for q in a['players'] if q['job']=='HUNTER' and q['tree']==p['tree'] and q['tal'] and q is not p]
            if peers:
                q=max(peers,key=lambda x:x['boss'])
                h.append('<p>同天赋点数本体对照：'+e(q['name'])+'。以本体为准，本人减对照，不代表可直接追回的伤害。</p>')
                h.append(table('指标 本人 对照 差值',[[label,p[k],q[k],p[k]-q[k]] for label,k in [('本体伤害','boss'),('钉刺跳数','ticks'),('钉刺伤害','sting')]]))
            if p['gaps']:h.append('<p>本体钉刺跳伤间隔超过20秒：'+e('、'.join(p['gaps']))+'</p>')
    recap=[[p['name'],t,v] for p in a['players'] for t,v in p.get('recap',[])]
    if recap:h.append('<h3>死亡回看 · 死前10秒内最后5次记录伤害（未扣过量）</h3>'+table('角色 时间 伤害来源',recap))
    return ''.join(h)

def report(data):
    index=probes()
    h=['''<!doctype html><html lang="zh"><meta charset="utf-8"><meta name="viewport" content="width=device-width"><title>NSA 战斗复盘</title>
<style>body{background:#101824;color:#e8eef6;font:15px/1.65 system-ui;margin:3% auto;width:94%;max-width:1180}h1,h3,b,summary{color:#65debd}section{padding:18px;background:#192636;border-radius:14px;margin:20px 0}div{overflow:auto}table{border-collapse:collapse;width:100%;white-space:nowrap}td,th{padding:7px 11px;text-align:right;border-bottom:1px solid #314456}td:first-child,th:first-child{text-align:left}th{color:#a7c2dc}tr:hover{background:#283e54}p{color:#bed1e3}summary{cursor:pointer;padding:6px}details{border-top:1px solid #334859}a{color:#96c6ff}</style>
<h1>NSA 0.8.1 / 战斗复盘</h1><p>按日志本地时间 · 战斗总时长计算 DPS，扣过量并合并可识别宠物。仅统计对生物伤害。本体按首领同名匹配，多目标或异名战请看总伤。缺少高级日志时天赋、装备和宠物归属可能不全。仅收录同一文件内起止完整的战斗。</p>''']
    h.append(' · '.join(f'<a href="#b{i}">{e(a["name"])} {e(a["start"][:16])}</a>' for i,a in enumerate(data)))
    prev={}
    for i,a in reversed(list(enumerate(data))):
        for p in a['players']:
            key=(a['id'],a['diff'],a['kill'],p['guid'])
            d=p['total']/a['dur']
            p['delta']=f"{d-prev[key]:+.1f}" if key in prev else '—'
            prev[key]=d
    for i,a in enumerate(data):
        ps=a['players'];dur=a['dur'];hun=[p for p in ps if p['job']=='HUNTER']
        h.append(f"""<section id="b{i}"><h2>{e(a['zone'])} / {e(a['name'])} · {'击杀' if a['kill'] else '未击杀'}</h2><p>{e(a['start'])} · {e(a['size'])}人 · {int(dur//60)}分{int(dur%60)}秒 · 跳过异常事件 {a['bad']} · {e(a['source'])}</p>""")
        h.extend((field(a,index),insights(a)))
        tree=lambda p:'/'.join(map(str,p['tree'])) if p['tal'] else '—'
        h.append('<h3>职业对照 · 治疗与承伤</h3><p>有效治疗扣除过量，不含吸收盾；承伤统计直接、周期、远程及近战伤害。按职业分组，不推断职责。</p>')
        h.append(table('职业 角色 天赋 DPS 有效治疗 HPS 承伤 打断 驱散 死亡',[[p['job'],p['name'],tree(p),round(p['total']/dur,1),p['heal'],round(p['heal']/dur,1),p['taken'],p['interrupt'],p['dispel'],p['death']] for p in sorted(ps,key=lambda x:x['job'])]))
        if hun:
            h.append('<h3>猎人对照 / 兽王·射击·生存</h3>')
            h.append(table('角色 天赋 DPS 本体伤害 钉刺施放 本体跳数 本体钉刺 自动 瞄准 奥术 多重 狙击 死亡',[[p['name'],tree(p),round(p['total']/dur,1),p['boss'],p['casts'].get('毒蛇钉刺',0),p['ticks'],p['sting'],*[p['casts'].get(x,0) for x in ['自动射击','瞄准射击','奥术射击','多重射击','狙击']],p['death']] for p in hun]))
            h.append('<p>技能列为成功施放次数。展开下方角色可查超过20秒的钉刺跳伤间隔；先排除无敌、转阶段和死亡，再判断是否漏补。</p>')
        h.append('<h3>全团 / Δ 对比上次同难度同结果</h3>')
        h.append(table('排名 角色 职业 天赋 DPS ΔDPS 总伤 本体 死亡',[[i+1,p['name'],p['job'],tree(p),round(p['total']/dur,1),p['delta'],p['total'],p['boss'] or '—',p['death']] for i,p in enumerate(ps)]))
        h.append('<h3>逐人技能 · 天赋节点 · 开战装备</h3>')
        for p in ps:
            h.append('<details><summary>'+e(p['name'])+'</summary><p>'+e(' / '.join(p['gear']) or '无装备快照')+'</p><p>'+e(' · '.join(f'{x} {v}' for x,v in sorted(p['tal'].items())) or '无天赋映射')+'</p>')
            if p['gaps']:h.append('<p>本体钉刺间隔：'+e('，'.join(p['gaps']))+'</p>')
            h.append(table('技能 伤害 占比 成功施放',[[s,v,f"{100*v/max(1,p['total']):.1f}%",p['casts'].get(s,'—')] for s,v in sorted(p['skills'].items(),key=lambda x:-x[1])]))
            if p['heals']:h.append(table('治疗技能 有效治疗',sorted(p['heals'].items(),key=lambda x:-x[1])))
            h.append('</details>')
        h.append('</section>')
    return ''.join(h)+'</html>'
def update():
    if not LOG.is_dir():raise SystemExit('找不到 Logs，请设置 NSA_GAME_DIR 指向游戏版本目录：'+str(GAME))
    cache=ROOT/'cache080';cache.mkdir(exist_ok=True)
    data={}
    for f in LOG.glob('WoWCombatLog*.txt'):
        sig=[f.stat().st_size,f.stat().st_mtime_ns,Path(__file__).stat().st_mtime_ns]
        out=cache/(f.name+'.json')
        try:j=json.loads(read(out))
        except ValueError:j={}
        if j.get('sig')!=sig:
            j={'sig':sig,'data':list(parse(f))}
            tmp=out.with_suffix('.tmp');tmp.write_text(json.dumps(j,ensure_ascii=False),encoding='utf8');tmp.replace(out)
        for a in j['data']:data[a['start'],a['id']]=a
    fights=sorted(data.values(),key=lambda a:stamp(a['start']),reverse=True)
    if not fights:print('暂无完整首领战，请等待日志写入。');return
    page=ROOT/'Review.html';tmp=ROOT/'Review.tmp';tmp.write_text(report(fights),encoding='utf8');tmp.replace(page)
    print(len(fights),'encounters:',page)
    return page
if __name__=='__main__':
    last=None;opened=False
    while True:
        try:
            now=[(p.name,p.stat().st_size,p.stat().st_mtime_ns) for p in list(LOG.glob('WoWCombatLog*.txt'))+files()]
            if now!=last:
                page=update();last=now
                if page and '--open' in sys.argv and not opened:webbrowser.open(page.as_uri());opened=True
        except OSError as err:
            if '--watch' not in sys.argv:raise
            print(err)
        if '--watch' not in sys.argv:break
        time.sleep(60)
