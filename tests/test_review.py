"""Synthetic fixtures only. Run python -m unittest discover -s tests"""
import sys, tempfile, unittest
from pathlib import Path
from unittest.mock import patch
sys.path.insert(0,str(Path(__file__).resolve().parents[1]/'tools'))
import review as r

class Report(unittest.TestCase):
    def test_log(self):
        with tempfile.TemporaryDirectory() as d:
            log=Path(d)/'sample.txt'
            player='Player-1-AB,"<example>",0x511,0'
            enemy='Creature-0-1,"Boss",0x10a48,0'
            rows=['ENCOUNTER_START,42,"Boss",1,5,1',
                  'COMBATANT_INFO,Player-1-AB,'+'0,'*23+'1487,[]',
                  f'SPELL_HEAL,{player},{player},1,Heal,2,1000,1000,300,0,nil',
                  f'SPELL_INTERRUPT,{player},{enemy},2,Stop,1',
                  f'SPELL_DISPEL,{player},{player},3,Clear,1',
                  f'SPELL_DAMAGE,{enemy},{player},4,Hit,1,110,110,10',
                  f'SPELL_DAMAGE,{player},{enemy},5,Blast,1,200,200,-1',
                  'ENCOUNTER_END,42,"Boss",1,5,1,10000',
                  'ENCOUNTER_START,43,"Partial",1,5,1']
            log.write_text(''.join('01/01/2026 12:00:00.000+0  '+x+'\n' for x in rows),encoding='utf8')
            a,=r.parse(log)
            p,=a['players']
            self.assertEqual((p['job'],p['heal'],p['taken'],p['boss'],p['interrupt'],p['dispel']),('PRIEST',700,100,200,1,1))
            with patch.object(r,'files',return_value=[]):
                page=r.report([a])
            self.assertIn('&lt;example&gt;',page)
            self.assertNotIn('<example>',page)
            self.assertNotIn('猎人对照',page)

    def test_samples(self):
        self.assertEqual(len(r.RANGES),9)
        a={'start':'01/01/2026 12:00:00.000+0','id':'42','dur':10,'players':[{'guid':'Player-1-AB','name':'Example'}]}
        t=int(r.epoch(a['start']))
        with tempfile.TemporaryDirectory() as d,patch.object(r,'files',return_value=[Path(d)/'s.lua']):
            for job,pair in r.RANGES.items():
                r.files()[0].write_text(f'"NSA80|{job}|Player-1-AB|42|{t}|{t+10}|10|1|0|5|10|0|0|7|10|3|5|0|0"')
                h=r.field(a,r.probes())
                self.assertIn(pair.split()[0],h)
                self.assertIn('60.0%',h)
                self.assertIn('未知',h)
            a['players'][0]['guid']='Player-1-CD'
            self.assertIn('未匹配',r.field(a,r.probes()))

if __name__=='__main__':
    unittest.main()
