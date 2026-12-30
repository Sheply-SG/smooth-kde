# Reviewed semantic localization matches (upstream Smooth 0.7.1)
Staging snapshot: 381 native UI strings, 6 switcher strings, 40 upstream catalogs, 26 QML source files. English key strings are the canonical upstream source; upstream en.txt is locale directives, not a duplicate message catalog. RU translations and call sites were used to disambiguate labels. No outside service or generated translations.

| Measure | Baseline | Reviewed |
|---|---:|---:|
| Native English/Russian | 381/381 each | 381/381 each |
| Native original match keys | 60 | 121 |
| Other 38 locales (native text per locale) | 60/381 | 121/381 |
| English fallback per other locale | 321 | 260 |
| Total non-EN/RU translated native strings | 2,280 | 4,598 |
| Switcher TS non-EN/RU complete | 3/6 | 4/6 |

63 reviewed mapping rows: 62 native + 1 switcher; one native row (power saver label "Экономия энергии") reclassifies a previous exact-RU match to the correct upstream Efficiency power-profile key rather than Save power action. Thus native gain is +61 keys, not +62. Total native coverage rises from 15.75% to 31.76%. No claims of complete multilingual UI: 260 platform-specific/unique strings remain English fallback, not invented translations. Switcher TS catalogs still use existing runtime limitations: the generator does not silently replace its QML runtime default or install Qt translator. Other UI remains unchanged.

## Guard
Mapping TSV stores exact Russian source label/current EN label/upstream English key/upstream Russian value/transform/manual semantic evidence. Generator fails on duplicate mapping, unknown transform, changed expected source/upstream RU, or broken placeholder parity. Existing EN and RU emitted exactly as before. Other locales use the translated canonical key only if placeholder set still matches. One special case: upstream Desktop {} → Desktop %1, requires exactly one anonymous placeholder; never reorder multiple placeholders. Simple colon/chevron formatting preserves label shape. No fuzzy matching at build time.

## Semantic audit
Reviewed same-function context: Balanced is power profile not financial Balance; Keyboard language is keyboard layout island not Layout of panel; animation Relaxed/Normal/Snappy correspond native presets; Persian/Hebrew/Islamic and East Asian calendar picker options correspond explicit calendar names; microphone/camera actual capture indicators; output device heading Play through, Volume mixer; Previous/Next original media controls. Rejected superficially similar Clear (weather, not deletion), Start (Windows menu vs timer), Pause (mixed command and status), actions with KDE-specific qualifier, middle-click close app (upstream closes all app windows whereas port closes selected task), unrelated labels, plurals with grammatical count ambiguity and multi-arg anonymous placeholders. English fallback intentional.

## Verification
Four unit tests verify single placeholder conversion, mismatch rejection, punctuation, original-dictionary drift and reviewed English placeholder drift. Full generator built all 40 MO/PO + switcher TS catalogs, compiled MO entries read back, and verified unchanged QML source hashes. No installation or master modification. This is coverage improvement, not human translation of Linux-specific copy.
