# Recordings

| File | Recording | Licence |
| --- | --- | --- |
| `steam_engine_huntsville.ogg` | [Steam engine.ogg](https://commons.wikimedia.org/wiki/File:Steam_engine.ogg), narrow-gauge 0-4-0 climbing a grade at Huntsville, Ontario; from pdsounds.org | Public domain |
| `big_steam_engine_steaq.flac` | [Big Steam Engine, perfect loop](https://freesound.org/people/steaq/sounds/594215/) by steaq, Freesound | See the licence on its page |
| `coach_whistle_connersaw8.flac` | [Coach whistle1](https://freesound.org/people/connersaw8/sounds/161662/) by connersaw8, Freesound | See the licence on its page |
| `p8_locomotive_wws.ogg` | [Prussian P8 passenger locomotive](https://commons.wikimedia.org/wiki/File:WWS_PrussianpassengersteamlocomotiveP-8.ogg), Work With Sounds project | CC BY 4.0 |
| `time_clock_wws.ogg` | [Clocking-in machine](https://commons.wikimedia.org/wiki/File:WWS_Clocking-inmachine.ogg), Work With Sounds project | CC BY 4.0 |
| `card_catalogue_wws.ogg` | [Card catalogue](https://commons.wikimedia.org/wiki/File:WWS_Cardcatalog.ogg), Work With Sounds project | CC BY 4.0 |
| `engine_telegraph_wws.ogg` | [Ship's engine order telegraph](https://commons.wikimedia.org/wiki/File:WWS_ShipSodekengineordertelegraph.ogg), Work With Sounds project | CC BY 4.0 |
| `signal_bell_wws.ogg` | [Signal bell](https://commons.wikimedia.org/wiki/File:WWS_Signalbell.ogg), Work With Sounds project | CC BY 4.0 |
| `traction_engine_whistle_wws.ogg` | [Traction engine whistle](https://commons.wikimedia.org/wiki/File:WWS_TractionEngineWhistle.ogg), Work With Sounds project | CC BY 4.0 |
| `anvil_wws.ogg` | [Blacksmith's anvil (shortened)](https://commons.wikimedia.org/wiki/File:WWS_Blacksmith8217sanvil.ogg), Work With Sounds project | CC BY 4.0 |
| `shovel_wws.ogg` | [Shovel and bucket at a forge](https://commons.wikimedia.org/wiki/File:WWS_Shovelandbucketforge.ogg), Work With Sounds project | CC BY 4.0 |
| `class_142_horn_ambiosis.flac` | [Train Diesel Double Horn from Class 142 with Reverb](https://freesound.org/s/316689/) by AMBIOSIS, Freesound; the held note is lengthened and the echo cut apart | [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/) |

`tools/audio.py` reshapes these into the samples in `assets/audio`. The exhaust beats come from
steaq's engine, and the simmer and roar from the first; the drain-cock and safety-valve steam comes from the second. The controls,
tools, bells and whistle come from the others, cut, cleaned and in places slowed down. Wheels, brakes and wreckage are synthesised, and so are the
diesels' engines and the shunter's horn (`tools/diesel.py`, which also cuts the railcar's horn from the recording).
