# SPDX-License-Identifier: GPL-3.0-only
from pathlib import Path
import tempfile,unittest,sys
sys.path.insert(0,str(Path(__file__).resolve().parents[1]/'scripts'))
from direct_supplements import rows_from_tsv,safe_label,merge_direct,identity_approvals
class Supplements(unittest.TestCase):
 def setUp(self):
  self.t=tempfile.TemporaryDirectory();self.d=Path(self.t.name)
  self.base=self.put('base','lang\tПример %1\nde\tBeispiel %1\nfr\tExemple %1\n')
  self.rows={'Пример %1':('Example %1',),'Windows':('Windows',),'<1м':('<1m',),'Поиск: ':('Search: ',)}
  self.langs={'de':{},'fr':{},'ru':{},'en':{}}
 def tearDown(self):self.t.cleanup()
 def put(self,n,s):p=self.d/n;p.write_text(s);return p
 def test_wide_long_exact(self):
  p=self.put('long','lang\tsource\ttranslation\nde\tWindows\tFenster\nfr\tПоиск: \tRecherche : \n')
  out=merge_direct(self.base,[p],{},self.rows,self.langs)
  self.assertEqual(out['de']['Windows'],'Fenster');self.assertEqual(out['fr']['Поиск: '],'Recherche : ')
 def test_identity_explicit(self):
  p=self.put('long','lang\tsource\ttranslation\nde\tWindows\tWindows\n')
  with self.assertRaises(ValueError):merge_direct(self.base,[p],{},self.rows,self.langs)
  i=self.put('review','lang\tsource\ttranslation\treason\nde\tWindows\tWindows\tReviewed cognate\n')
  approved=identity_approvals(i);self.assertEqual(merge_direct(self.base,[p],approved,self.rows,self.langs)['de']['Windows'],'Windows')
  with self.assertRaises(ValueError):merge_direct(self.base,[],approved,self.rows,self.langs)
 def test_invalid_key_locale_duplicate(self):
  for row in ('de\tUnknown\tText','ru\tWindows\tОкна','de\tПример %1\tBeispiel %1','de\tWindows\tFenster\nde\tWindows\tFenster'):
   p=self.put('long','lang\tsource\ttranslation\n'+row+'\n')
   with self.assertRaises(ValueError):merge_direct(self.base,[p],{},self.rows,self.langs)
 def test_placeholder_whitespace_markup(self):
  self.assertTrue(safe_label('<1м','<1 min','<1m'));self.assertTrue(safe_label('Поиск: ','Suche: ','Search: '))
  for bad in ('<script>','<1m<script>','1m & x','< 1m\u202e','<2m','<1m\n','<1%1m'):
   self.assertFalse(safe_label('<1м',bad,'<1m'),bad)
  self.assertFalse(safe_label('Поиск: ','Suche:','Search: '))
  self.assertFalse(safe_label('Пример %1','Beispiel %2','Example %1'))
  self.assertFalse(safe_label('Windows','<1m','Windows'))
 def test_orthographic_joiners(self):
  self.assertTrue(safe_label("Пример","می\u200cرود","Example"))
  self.assertTrue(safe_label("Пример","क्\u200dष","Example"))
  for invalid in ("abc\u200cdef","مرحبا\u200f","مرحبا\u200e","a\ufeffb","a\u061cb","a\u00adb"):
   self.assertFalse(safe_label("Пример",invalid,"Example"),repr(invalid))
 def test_malformed_headers(self):
  for s in ('lang\tWindows\tWindows\nde\tA\tB\n','lang\tWindows\nde\tA\tB\n','lang\tsource\ttranslation\nde\tWindows\n','foo\tWindows\n'):
   p=self.put('bad',s)
   with self.assertRaises(ValueError):list(rows_from_tsv(p))
if __name__=='__main__':unittest.main()
