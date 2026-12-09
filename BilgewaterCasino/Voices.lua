-- Voice lines and creature sounds from the game's own sound files.
--
-- Each cue lists groups of FileDataIDs, best first. A random line from the
-- first group the client actually has is played; PlaySoundFile reports when a
-- file is missing, so older clients fall back to older recordings, and finally
-- to the addon's own synthesized sound (if the cue names one).
-- IDs come from the wowdev community listfile (tools note in README).
local ADDON, ns = ...
local FX = ns.FX
local random = math.random

local V = {
  kettles = {
    hello = {
      { 549471, 549480, 549490, 549508, 549517 },                        -- Trade Prince Gallywix, greetings
      { 550805, 550806, 550809, 550813, 550819, 550820 },                -- goblin vendor ("Time is money, friend!")
    },
    feature = {
      { 549440, 549449, 549452, 549455, 549463, 549464, 549468, 549481, 549500, 549505, 549516, 549518, 549519, 549520 }, -- Gallywix yells
      { 550870, 550872, 550878, 550880, 550904 },                        -- goblin vendor, excited
      { 550817, 550818 },
    },
    bigwin = {
      { 549448, 549496, 549438, 549472, 549479, 549482, 549484, 549488, 549513, 549515 }, -- Gallywix gloating
      { 541890, 542010, 541894, 541902, 541940, 541985 },                -- goblin cheers and laughs
      { 550817, 550818 },
    },
    bye = {
      { 550875, 550876, 550881, 550884, 550885, 550890, 550891, 550897, 550899, 550907 },
      { 550807, 550808, 550812, 550814 },
    },
  },
  wolves = {
    hello = {
      { 1058560, 1058561, 1058562, 1058563, 1058564 },                   -- Drek'Thar, greetings
      { 557843, 557846, 557847, 557853, 557854 },                        -- orc elder
    },
    feature = {
      { 1058520, 1058521, 1058522, 1058523, 1058524, 1058525, 1058526, 1058527, 1058528, 1058529, 1058530, 1058531, 1058532, 1058533, 1058534 },
      { 541306, 541312 },
    },
    bigwin = {
      { 1123661, 1123662, 1123663, 1123664, 1123665, 1123666, 1123667, 1123668, 1123669 },
      { 557848, 557852 },
    },
    bye = {
      { 1058555, 1058556, 1058557, 1058558, 1058559 },
      { 557849, 557850, 557851, 557855, 557857 },
    },
    howl = {
      { 564234, 564235, 564241, 564245 },                                -- ghost wolf
      { 564215, 564222, 564224, 564229, 564211, 564217 },                -- wolf
      synth = "howl",
    },
  },
  worgen = {
    hello = {
      { 551178, 551182, 551197, 551201, 551198, 551207, 551209, 551205 }, -- Genn Greymane, greetings
      { 564297, 564298, 564299, 564303, 564308, 564309 },                -- Gilnean townsfolk
      { 564279, 564288 },                                                -- worgen fidgets
    },
    feature = {
      { 551193, 551200, 551210, 551212, 551208, 551181, 551196, 551217 }, -- Greymane, battle cries
      { 564281, 564280 },                                                -- worgen aggro
    },
    bigwin = {
      { 551180, 551191, 551189, 551202 },                                -- Greymane, triumphant
      { 564278, 564283, 564285, 564287 },                                -- worgen attacks
    },
    bye = {
      { 564291, 564292, 564300, 564301, 564302, 564307, 564313 },        -- Gilnean farewells
      { 564279, 564288 },
    },
    growl = {
      { 564281, 564278, 564283, 564285, 564287 },                        -- worgen snarls
      synth = "growl",
    },
    howl = {
      { 564215, 564222, 564224, 564229, 564211, 564217 },                -- wolf howls
      synth = "howl",
    },
  },
  faire = {
    hello = {
      { 552195, 552196, 552197, 552198, 552200, 552210 },                -- a Faire barker, greetings
      { 550437, 550438, 550445, 550446, 550447, 550449 },                -- gnome carnies
    },
    feature = {
      { 540694, 540707, 540493, 540463 },                                -- cheers
      { 567069 },                                                        -- the Faire gate
    },
    bigwin = {
      { 540676, 540703, 540712 },                                        -- "Congratulations!"
      { 540694, 540707 },
    },
    bye = {
      { 552199, 552205, 552208, 552209 },
      { 550434, 550439, 550443, 550444, 550448 },
    },
    laugh = {
      { 540739, 540267 },
    },
    boom = {
      { 566373, 566585, 566862, 565731, 567011, 566876 },                -- firework bursts
      synth = "firework",
    },
    whistle = {
      { 622172, 622174, 622176, 622178, 622180 },                        -- firework whistles
    },
  },
  bass = {
    hello = {
      { 1522891, 1522893, 1522894 },                                     -- Riggle Bassbait, the tournament host
      { 552195, 552196, 552197, 552198, 552200, 552210 },                -- an angler's greeting
    },
    feature = {
      { 1522895, 1522896, 1522891 },
      { 540694, 540707 },                                                -- cheers
    },
    bigwin = {
      { 540676, 540703, 540712 },                                        -- "Congratulations!"
      { 540694, 540707 },
    },
    bye = {
      { 552199, 552205, 552208, 552209 },
    },
    splash = {
      { 568970, 569044, 569285 },                                        -- fishing bobber plop
      synth = "splash",
    },
    reel = {
      { 3610663, 3610665 },                                              -- casting / reeling in
      { 568970, 569044 },
      synth = "splash",
    },
    boom = {
      { 554520, 554531 },                                                -- explosions
      synth = "slam",
    },
  },
  roulette = {
    hello = {
      { 549672, 549676, 549673, 549675 },                                -- Gazlowe, greetings
      { 550871, 550882, 550886, 550889, 550893, 550894, 550895, 550898 }, -- goblin croupier
    },
    feature = {
      { 549674, 1052993, 1052996, 1053028 },                                                        -- Gazlowe
      { 1052983, 1052985, 1052987 },
      { 550870, 550872, 550878, 550880 },                                -- goblin, excited
    },
    bigwin = {
      { 1052993, 1052994, 1052995 },
      { 550817, 550818, 550870, 550880 },
    },
    bye = {
      { 549676, 549673, 1053018, 1053019, 1053020 },
      { 550875, 550876, 550881, 550884, 550885, 550890, 550891, 550897 }, -- goblin farewells
    },
    nomore = {                                                           -- the croupier as the ball goes round
      { 550835, 550840, 550842, 550844, 550848, 550854, 550856, 550858 },
    },
    lose = {                                                             -- a goblin, rubbing it in
      { 550873, 550874, 550877, 550883, 550887, 550888, 550892, 550896, 550903, 550905 },
    },
  },
  keno = {
    hello = {
      { 555177, 555184, 555186 },                                        -- Mekkatorque
      { 550372, 550373, 550376, 550378, 550381, 550386, 550387, 550388 }, -- the gnome running the hopper
      { 540490, 540505, 540469 },
    },
    feature = {
      { 555180, 555181, 555191 },
      { 540493, 540463, 540434, 540445 },                                -- gnome cheers
    },
    bigwin = {
      { 555178, 555185, 555182 },
      { 540493, 540434 },
    },
    bye = {
      { 555188, 555194, 555226 },
      { 540485 },
    },
    tick = {
      { 540493, 540463, 540434, 540445 },                                -- a gnome cheers a catch
      synth = "keno_hit3",
    },
    lose = {
      { 550433, 550436, 550440, 550441, 550452, 550458, 550462, 550466 }, -- a gnome, unimpressed
      { 550375, 550379, 550380, 550383, 550385 },
    },
  },
  dice = {
    hello = {
      { 547863, 547865, 547868, 547870, 547871, 547873, 547874, 547875 }, -- the dwarf behind the bar
      { 540077, 540082, 540072, 540073 },
    },
    feature = {
      { 540024, 540070, 540076, 539977, 540014 },                        -- the bar cheers
    },
    bigwin = {
      { 540065, 540058, 540039, 540042 },                                -- congratulations
      { 540024, 540070 },
    },
    bye = {
      { 547864, 547867, 547872, 547877, 547881, 547884, 547886, 547896 },
      { 540073, 540077 },
    },
    roll = { synth = "dice_throw" },                                      -- the addon's own throw sound
    lose = {
      { 8496552, 8496554, 8496556, 8496558, 8496560 },                   -- a Dark Iron, pissed
      { 547866, 547869, 547876, 547879, 547883, 547889, 547892, 547894 }, -- the barkeep, unimpressed
      synth = "grunt",
    },
  },
  blackjack = {
    hello = {
      { 544900, 544901, 544902, 544903, 544904, 544905 },                -- Baron Revilgaz, greetings
      { 550835, 550840, 550842, 550844, 550848, 550854, 550856, 550858 }, -- the goblin dealer
    },
    feature = {
      { 550870, 550872, 550878, 550880 },                                -- goblin, excited
      { 1052983, 1052985, 1052987 },
    },
    bigwin = {
      { 550817, 550818, 550870, 550880 },
      { 1052993, 1052994, 1052995 },
    },
    bye = {
      { 544900, 544902, 544901 },
      { 550875, 550876, 550881, 550884, 550885, 550890, 550891, 550897 }, -- goblin farewells
    },
    lose = {                                                             -- the dealer, rubbing it in
      { 550873, 550874, 550877, 550883, 550887, 550888, 550892, 550896, 550903, 550905 },
    },
  },
  firelands = {
    hello = {
      { 558805, 558798, 558766 },                                        -- Ragnaros, arrival
      { 548401, 548403, 548402 },                                        -- Majordomo Executus
    },
    feature = {
      { 558782, 558804, 558811 },                                                -- Ragnaros, special attacks
      { 548405, 548406 },                                                -- Executus, summon
    },
    bigwin = {
      { 558795, 558767, 558770, 558797 },                                                        -- Ragnaros, slay
      { 548399 },
    },
    bye = {
      { 558802, 558778, 558783 },                                                        -- Ragnaros, death
      { 548400 },                                                        -- Executus, defeat
    },
    lava = {
      { 558776, 558774, 558786, 558789, 558799 },                        -- Ragnaros, attacks
      synth = "lava",
    },
    eruption = {
      { 569062, 568641, 568527, 569147 },                                -- fire nova, flamestrike, lava burst
      synth = "eruption",
    },
  },
  plinko = {
    hello = {
      { 552195, 552196, 552197, 552198, 552200, 552210 },                -- a Faire barker, greetings
      { 550437, 550438, 550445, 550446, 550447, 550449 },                -- gnome carnies
    },
    feature = {
      { 540694, 540707, 540493, 540463 },                                -- the crowd cheers
    },
    bigwin = {
      { 540676, 540703, 540712 },                                        -- "Congratulations!"
      { 567069 },                                                        -- the Faire gate
    },
    lose = {
      { 540739, 540267 },                                                -- a carnie's laugh
    },
    bye = {
      { 552199, 552205, 552208, 552209 },
      { 550434, 550439, 550443, 550444, 550448 },
    },
  },
  lunar = {
    hello = {
      { 556542, 556543, 556546, 556549, 556550, 556551 },                -- a night elf greeter at the Lunar Festival
    },
    feature = {
      { 540024, 540070, 540076, 539977, 540014 },                        -- the crowd cheers
    },
    bigwin = {
      { 540065, 540058, 540039, 540042 },                                -- congratulations
      { 556556, 556558 },                                                -- an elder's greeting
    },
    bye = {
      { 556547, 556552, 556553, 556554, 556555 },                        -- night elf farewells
    },
    firework = {
      { 565731, 566373, 566585, 566862, 566876, 567011 },                -- festival fireworks
      synth = "eruption",
    },
  },
  smokywood = {
    hello = {
      { 547893, 547899, 547905, 547907, 547901, 547895 },                -- a dwarf greeter (Greatfather Winter)
    },
    feature = {
      { 540024, 540070, 540076, 539977, 540014 },                        -- the crowd cheers
      { 564814 },                                                        -- a yeti's roar
    },
    bigwin = {
      { 540065, 540058, 540039, 540042 },                                -- congratulations
    },
    bye = {
      { 547896, 547898, 547897, 547903 },                                -- dwarf farewells
    },
    jingle = {
      { 568154 },                                                        -- a little bell
      synth = "jingle",
    },
  },
  boars = {
    hello = {
      { 996870, 996866, 996876 },                                                -- Charlga Razorflank (Cataclysm), intro / aggro
      { 546066 },                                                        -- Charlga Razorflank (classic), aggro
      { 558712, 558710 },                                                -- quilboar pre-aggro / aggro
    },
    feature = {
      { 996874, 996876, 996878 },                                        -- Charlga, spell casts
      { 558709, 558714, 558716, 558717 },                                -- quilboar attacks
    },
    bigwin = {
      { 996872, 996810, 996814, 996818 },                                                        -- Charlga, kill
      { 546067 },
      { 558710 },
    },
    bye = {
      { 996868, 996838, 996840 },                                                        -- Charlga, death
      { 558711 },
    },
    grunt = {
      { 558709, 558714, 558716, 558717, 558718, 558719 },                -- quilboar grunts and squeals
      synth = "grunt",
    },
  },
  murlocs = {
    hello = {
      { 1404466, 1404467, 1404472 },                                              -- Mr. Mrglglrm, greetings
      { 555998 },                                                        -- murloc pre-aggro
      { 555997, 555992 },                                                -- murloc aggro
    },
    feature = {
      { 1404468, 1404469, 1404470 },                                              -- Mr. Mrglglrm
      { 556003, 556004, 556005 },                                        -- murloc attacks
    },
    bigwin = {
      { 1404470, 1404471, 1404468 },
      { 544714 },                                                        -- baby murloc dance
      { 556006, 556000 },
    },
    bye = {
      { 1404472, 1404466, 1404471 },
      { 555995 },                                                        -- murloc death
    },
    gurgle = {
      { 555993, 556001, 556002, 555998, 556003 },                        -- murloc fidgets and gurgles
      synth = "gurgle",
    },
  },
  winds = {
    hello = {
      { 544434, 544435, 544446 },                                        -- Asim al Akir, event lines
      { 562360 },                                                        -- Prince Thunderaan, aggro
      { 548054, 548044 },                                                -- air elemental pre-aggro / aggro
    },
    feature = {
      { 544461, 544429, 544437 },                                        -- Asim al Akir
      { 562363, 562355, 562357 },                                        -- Prince Thunderaan, attacks
      { 548047, 548048, 548050 },                                        -- air elemental attacks
    },
    bigwin = {
      { 544449, 544454, 544456 },                                        -- Asim al Akir, critical attacks
      { 562356 },                                                        -- Thunderaan
      { 548046 },
    },
    bye = {
      { 562359, 1499932, 1499933, 1499934 },                                                        -- Thunderaan, death
      { 548049 },                                                        -- air elemental death
    },
    gust = {
      { 982361, 982363, 982365, 982367, 982369, 548053 },                -- wind gusts, air elemental loop
      synth = "gust",
    },
    thunder = {
      { 569222, 568516, 568188, 569544, 569513, 568529 },                -- thunderclap, lightning bolt impacts
      synth = "thunder",
    },
  },
  treats = {
    hello = {
      { 551670, 551687, 551698 },                                        -- the Headless Horseman: beckon, request, return
    },
    feature = {
      { 551673, 551686, 551696, 551705 },                                -- the Horseman: fire, conflagration, special, bomb
    },
    bigwin = {
      { 551676, 551703, 551682 },                                        -- the Horseman: slay, laughs
    },
    bye = {
      { 551680, 551695, 551684 },                                                -- the Horseman: out, death
    },
    laugh = {
      { 551703, 551682 },                                                -- the Horseman's laugh
      synth = "laugh",
    },
  },
  crew = {
    hello = {
      { 553112, 553110, 553135, 553137 },                                -- Kel'Thuzad: Naxxramas taunts
      { 553124, 553109, 553117 },
    },
    feature = {
      { 553122, 553143, 553120, 553106 },                                -- "Minions, servants, soldiers of the cold dark..."
      { 553113, 553108, 553119 },
    },
    bigwin = {
      { 553132, 553123, 553131, 553163, 553167 },                                                -- frost blast, slay
      { 553131, 553115, 553127 },
    },
    bye = {
      { 553136, 553126, 553140, 553141 },                                                -- "Master, I require aid!" / death
      { 553116, 553141 },
    },
    cat = {
      { 545949, 545948 },                                                -- an irritated cat
      synth = "meow",
    },
    grief = {
      { 553142 },                                                        -- Mr. Bigglesworth!
      synth = "meow",
    },
    skull = {
      { 568670, 569139 },                                                -- death coil, bone armor
      synth = "slam",
    },
    frost = {
      { 569310, 568471 },
      synth = "gem_lock",
    },
  },
  anubis = {
    hello = {
      { 560666, 560667, 560671, 560673 },                                -- the Prophet Skeram greets you
      { 548692, 548696 },                                                -- Fankriss: trespassers
    },
    feature = {
      { 546621, 546628, 546626, 546620 },                                -- C'Thun whispers
      { 563648, 563657 },
    },
    judgment = {
      { 548695, 548694, 548693 },                                        -- Fankriss passes sentence
      { 563656, 563645 },
    },
    bigwin = {
      { 546627, 563650, 563651, 563653 },                                -- "death is close", the Twin Emperors gloat
      { 560670, 560672 },
    },
    bye = {
      { 546633, 546636, 560669 },
    },
    orb = {
      { 568678, 568859 },                                                -- arcane burst, soulstone
      synth = "gem_lock",
    },
    swarm = {
      { 546605, 546603, 546600, 546598 },                                -- crypt-fiend skitter
      synth = "chomp",
    },
    ice = {
      { 569378, 569310 },
      synth = "gem_lock",
    },
  },
  heist = {
    hello = {
      { 562044, 562055, 562053, 562047 },                                -- a Defias thief sizing you up
      { 541892, 541923, 541970, 541950 },                                -- goblin "hello"
    },
    feature = {
      { 562057, 562052, 562054, 562045 },                                -- the thief strikes
      { 541890, 542010 },                                                -- goblin cheers
    },
    bigwin = {
      { 541890, 542010, 541792, 541848 },                                -- cheers
      { 541902, 541894 },
    },
    bye = {
      { 541887, 541888, 541920, 541929 },                                -- goblin goodbyes
    },
    laugh = {
      { 541902, 541894, 541940, 541985 },
      synth = "laugh",
    },
    stealth = {
      { 569423, 568798 },                                                -- Stealth / Vanish
      synth = "sneak",
    },
    lockpick = {
      { 567613, 567614, 567609 },                                        -- picking a lock
      synth = "click",
    },
    coin = {
      { 567428, 567413 },                                                -- loot coins
      synth = "coin",
    },
  },
  wanted = {
    hello = {
      { 563405, 563382, 563412 },                                        -- Vanessa VanCleef: intro, aggro
      { 547946 },                                                        -- Edwin VanCleef: "None may challenge the Brotherhood!"
    },
    feature = {
      { 563375, 563384, 563394 },                                        -- Vanessa VanCleef
      { 547945, 547944, 547947 },                                        -- Edwin VanCleef
    },
    bigwin = {
      { 563372, 563386, 563395 },                                        -- Vanessa VanCleef, critical attacks
      { 547943 },                                                        -- Edwin VanCleef, slay
    },
    bye = {
      { 563378, 563388, 563415 },                                                -- Vanessa VanCleef, finale
    },
    gunshot = {
      { 567721, 567718, 567722 },                                        -- gunfire
      synth = "gunshot",
    },
  },
  booty = {
    hello = {
      { 540806, 540825, 540808 },                                                -- Bloodsail pirates, before a fight
      { 550805, 550806, 550809, 550813 },                                -- Booty Bay goblins ("Time is money, friend!")
    },
    feature = {
      { 540808, 540824, 540806 },                                                -- pirates, charging in
      { 558085, 558086 },                                                -- a parrot squawk
      { 550870, 550872, 550878 },
    },
    bigwin = {
      { 540807, 540810, 540813, 540817, 540818, 540821 },                -- pirates, swinging
      { 541890, 542010, 541894 },                                        -- goblin cheers
    },
    bye = {
      { 550875, 550876, 550881, 550884 },                                -- goblin farewells
    },
    parrot = {
      { 558085, 558086, 558087, 558088 },
      synth = "whistle",
    },
    gull = {
      { 559721, 559722, 559724, 559727, 559729, 559733, 559734, 559751 },
      synth = "whistle",
    },
    cannon = {
      { 545875, 545876, 545877, 545878 },                                -- ship's cannon
      { 554520, 554531 },
      synth = "slam",
    },
  },
  onyxia = {
    hello = {
      { 547605, 547606, 547609 },                                                -- a great dragon, before and on aggro
    },
    feature = {
      { 547606, 547608, 547610 },                                        -- the dragon roars
      { 547647, 547644 },                                                -- whelps, aggro
    },
    bigwin = {
      { 547608, 547610, 547606 },
    },
    bye = {
      { 547604, 547611, 547601 },                                                        -- the dragon's death roar
    },
    roar = {
      { 547609, 547600, 547607, 547596 },                                -- dragon attacks
      synth = "slam",
    },
    whelp = {
      { 547641, 547634, 547642, 547647, 547644 },                        -- whelp attacks and aggro
      synth = "whistle",
    },
    wings = {
      { 547602, 547603, 547598 },                                        -- huge wing flaps
      synth = "whoosh",
    },
  },
  kodo = {
    hello = {
      { 545807, 545805, 545808, 545806 },                                -- Cairne Bloodhoof, greetings
    },
    feature = {
      { 545804, 545809, 545807 },                                                -- Cairne Bloodhoof, aggro
      { 553332 },                                                        -- a kodo bellows
    },
    bigwin = {
      { 545804, 545809, 545805 },
      { 553332, 553324 },
    },
    bye = {
      { 545806, 545808, 545805 },
    },
    kodo = {
      { 553332, 553324, 553323, 553331, 553330 },                        -- kodo bellows and stomps
      synth = "growl",
    },
    strider = {
      { 561390, 561393, 561396 },                                        -- plainstriders
      synth = "whistle",
    },
  },
  azshara = {
    hello = {
      { 572380, 572382, 572392 },                                                -- Queen Azshara (Well of Eternity)
      { 556115, 556116 },                                                -- naga
    },
    feature = {
      { 572384, 572386, 572388, 572390 },                                -- Azshara, her court's events
      { 556107, 556109 },
    },
    bigwin = {
      { 572396, 572398, 572400 },                                                -- Azshara, slay
      { 572392 },
    },
    bye = {
      { 572394, 572390, 572392 },                                                        -- Azshara, reset
    },
    queen = {
      { 572340, 572342, 572344, 572346, 572348 },                        -- Azshara, casting
      { 556107, 556109 },                                                -- naga attacks
      synth = "orb_land",
    },
  },
  vault = {
    hello = {
      { 545429, 545476, 545489, 545491 },                                -- Brann, greetings
    },
    feature = {
      { 545384, 545473, 545394, 545406 },                                                -- Brann, the vault opens
      { 545387, 545446, 545409 },
    },
    bigwin = {
      { 545398, 545439, 545401 },                                        -- Brann, cheering
    },
    bye = {
      { 545415, 545391, 545478, 545466 },                                -- Brann, farewells
    },
    anvil = {
      { 569814, 569822, 569799, 569809, 569819 },                        -- hammer on the anvil
      { 569820 },
      synth = "slam",
    },
  },
  arena = {
    hello = {
      { 540806, 540825, 540808 },                                                -- pirates, sizing up a fight (Short John's crew)
      { 557843, 557846, 557847, 557853, 557854 },                        -- an orc, greetings
    },
    feature = {
      { 540808, 540824, 540806 },                                                -- charging into the pit
      { 540694, 540707, 540493, 540463 },                                -- the crowd cheers
    },
    bigwin = {
      { 540024, 540070, 540076, 539977, 540014 },                        -- the stands go wild
      { 557848, 557852 },                                                -- an orc, triumphant
      { 541890, 542010, 541894 },                                        -- goblin bookies cheer
    },
    bye = {
      { 557849, 557850, 557851, 557855, 557857 },                        -- an orc, farewells
      { 550875, 550876, 550881, 550884 },
    },
    punch = {
      { 569814, 569822, 569799, 569809, 569819 },                        -- a heavy hit
      synth = "slam",
    },
    roar = {
      { 540024, 540070, 540076, 539977, 540014 },                        -- the crowd roars
      { 540694, 540707 },
      synth = "eruption",
    },
  },
  pit = {                                                                -- Gadgetzan Deathroll: goblins at the pit
    hello = {
      { 550835, 550840, 550842, 550844, 550848, 550854, 550856, 550858 }, -- the goblin bookie
    },
    feature = {
      { 550870, 550872, 550878, 550880 },                                -- the crowd, excited
      { 1052983, 1052985, 1052987 },
    },
    bigwin = {
      { 550817, 550818, 550870, 550880 },
      { 1052993, 1052994, 1052995 },
    },
    bye = {
      { 550875, 550876, 550881, 550884, 550885, 550890, 550891, 550897 }, -- goblin farewells
    },
    lose = {
      { 550873, 550874, 550877, 550883, 550887, 550888, 550892, 550896, 550903, 550905 },
      synth = "grunt",
    },
  },

}
-- Sound effects from the game's own files, layered on the addon's sounds (see THEME below).
local SFX = {
  coins = { { 567413, 567428 } },
  firework = { { 565731, 566373, 566585, 566862, 566876, 567011 } },       -- festival fireworks
  launch = { { 565761, 566643, 566929 } },                                -- a rocket launcher
  templegong = { { 565564 } },                                            -- a great gong                                         -- loot coins
  -- table games
  lottery = { { 566121, 566877, 566543, 566430, 565631 } },               -- the goblin lottery booth opening
  gnomemachine = { { 565405, 565673, 567163, 565325, 566223 } },          -- gnome machinery whirring up
  tavern = { { 540024, 540070, 539977 } },                                -- someone at the bar cheers
  coin_small = { { 567428 } },
  -- Rainbow Catch
  bobber = { { 568970, 569044, 569285 } },                                -- fishing bobber plop
  fishbite = { { 569816 } },
  splashbig = { { 540232, 540233 } },                                     -- diving in
  baby = { { 544712, 544713, 544715, 554964, 554967, 554970, 554965, 554968, 554971 } }, -- baby murloc chirps
  babydance = { { 544714 } },                                             -- the baby murloc dance
  mrgl_aggro = { { 555992, 555997, 556006, 556000, 555998 } },            -- murloc war cries
  mrgl_attack = { { 556003, 556004, 556005 } },
  -- Hallow's Treats
  crunch = { { 567525, 567612 } },                                        -- eating
  pumpkin = { { 558600, 558605, 558599, 558601, 558604 } },               -- pumpkin soldiers
  candlefx = { { 566978, 566537 } },
  -- Most Wanted
  cock = { { 567719, 567720, 567723 } },                                  -- a gun being loaded
  -- Four Winds
  serpent = { { 564141, 564137, 564144, 564133 } },                       -- wind serpent cries
  bolt = { { 568188, 568516, 569513, 569544, 565400, 566816 } },          -- lightning strikes
  -- Goblin Gumbo Kettles
  bubble = { { 565740 } },                                                -- an alchemy cauldron bubbling
  boom = { { 554520, 554531 } },                                          -- explosions
  rocket = { { 559339, 559341, 559343, 559345, 559348 } },                -- rocket chickens
}

-- When a game plays one of the addon's sounds, also play a themed one:
-- [game][sound] = { cue, chance } (cue in SFX, or a creature cue of that game).
local THEME = {
  common = { win_big = { "coins", 0.8 }, collect = { "coins", 1 } },
  kettles = { spin_start = { "bubble", 0.35 }, kettle = { "bubble", 0.6 }, feature = { "rocket", 1 }, freespins = { "boom", 0.7 }, slam = { "boom", 0.5 } },
  wolves = { feature = { "howl", 1 }, win_big = { "howl", 0.5 }, freespins = { "howl", 0.6 } },
  worgen = { feature = { "howl", 1 }, win_big = { "growl", 0.6 }, freespins = { "howl", 0.7 }, slam = { "growl", 0.5 }, spin_start = { "growl", 0.08 } },
  faire = { feature = { "boom", 1 }, win_big = { "boom", 0.7 }, freespins = { "whistle", 0.8 }, cascade = { "laugh", 0.03 } },
  bass = { feature = { "splash", 1 }, win_big = { "splash", 0.6 }, freespins = { "reel", 0.8 }, reel_stop = { "splash", 0.05 } },
  boars = { feature = { "grunt", 1 }, win_big = { "grunt", 0.6 }, slam = { "grunt", 0.5 }, freespins = { "grunt", 0.6 } },
  murlocs = { splash = { "bobber", 0.8 }, win_small = { "baby", 0.45 }, win_big = { "babydance", 0.7 }, feature = { "mrgl_aggro", 1 },
    freespins = { "splashbig", 0.8 }, collect = { "mrgl_attack", 0.7 }, reel_stop = { "fishbite", 0.06 } },
  winds = { feature = { "serpent", 1 }, win_big = { "bolt", 0.6 }, freespins = { "serpent", 0.7 } },
  treats = { chomp = { "crunch", 0.55 }, candle = { "candlefx", 0.5 }, feature = { "pumpkin", 1 }, win_big = { "laugh", 0.35 }, freespins = { "pumpkin", 0.6 } },
  crew = { feature = { "frost", 1 }, freespins = { "frost", 0.8 }, win_big = { "cat", 0.5 }, slam = { "skull", 0.5 }, spin_start = { "cat", 0.04 } },
  anubis = { feature = { "orb", 1 }, freespins = { "orb", 0.8 }, cascade = { "swarm", 0.12 }, slam = { "swarm", 0.5 } },
  heist = { feature = { "stealth", 1 }, freespins = { "stealth", 0.8 }, win_big = { "laugh", 0.35 }, collect = { "coin", 1 }, cascade = { "lockpick", 0.2 } },
  wanted = { whoosh = { "cock", 0.5 }, feature = { "cock", 1 }, win_big = { "gunshot", 0.4 }, freespins = { "cock", 0.7 } },
  onyxia = { feature = { "roar", 1 }, freespins = { "whelp", 1 }, win_big = { "roar", 0.4 }, spin_start = { "wings", 0.06 }, slam = { "roar", 0.4 } },
  kodo = { feature = { "kodo", 1 }, freespins = { "kodo", 0.8 }, win_big = { "kodo", 0.4 }, spin_start = { "strider", 0.04 } },
  azshara = { freespins = { "queen", 0.8 }, win_big = { "queen", 0.3 }, feature = { "queen", 1 }, reel_stop = { "bobber", 0.04 } },
  vault = { feature = { "anvil", 1 }, win_big = { "anvil", 0.5 }, reel_stop = { "anvil", 0.04 } },
  roulette = { spin_start = { "lottery", 0.9 }, chips_win = { "coins", 0.6 }, chips_sweep = { "coin_small", 0.4 }, win_big = { "boom", 0.4 } },
  keno = { spin_start = { "gnomemachine", 0.9 }, keno_hit4 = { "tick", 0.5 }, keno_hit5 = { "tick", 0.7 }, keno_hit6 = { "tick", 0.9 } },
  dice = { dice_throw = { "tavern", 0.15 }, chips_win = { "coins", 0.6 }, win_big = { "tavern", 0.6 } },
  blackjack = { chips_win = { "coins", 0.6 }, anticipation = { "tavern", 0.3 }, chips_sweep = { "coin_small", 0.4 } },
  firelands = { feature = { "eruption", 1 }, win_big = { "eruption", 0.6 }, freespins = { "lava", 0.7 } },
  plinko = { feature = { "firework", 1 }, win_big = { "firework", 0.5 }, pocket = { "coin_small", 0.25 } },
  lunar = { feature = { "firework", 1 }, freespins = { "launch", 0.8 }, win_big = { "firework", 0.4 }, gong = { "templegong", 0.5 } },
  smokywood = { feature = { "jingle", 1 }, freespins = { "jingle", 0.7 }, win_big = { "jingle", 0.4 } },
  arena = { feature = { "roar", 1 }, freespins = { "roar", 0.8 }, win_big = { "roar", 0.5 }, slam = { "punch", 0.6 } },
  pit = { dice_throw = { "tavern", 0.12 }, chips_win = { "coins", 0.6 }, slam = { "grunt", 0.4 } },
  booty = { feature = { "parrot", 1 }, freespins = { "gull", 0.8 }, win_big = { "cannon", 0.4 }, spin_start = { "gull", 0.04 }, slam = { "cannon", 0.3 } },
}
ns.SoundTheme, ns.SoundFx = THEME, SFX

local lastSfx = {}
local function playSet(set, channel)
  for g = 1, #set do
    local group = set[g]
    local start = random(#group)
    for k = 0, #group - 1 do
      if PlaySoundFile(group[(start + k - 1) % #group + 1], channel) then return true end
    end
  end
  return false
end

-- Play a themed sound effect for a game (no gap rule; each cue at most every 0.3s).
function FX.Sfx(game, cue)
  if ns.db and ns.db.mute then return false end
  local now = GetTime()
  if lastSfx[cue] and now - lastSfx[cue] < 0.3 then return false end
  lastSfx[cue] = now
  if SFX[cue] then return playSet(SFX[cue], "SFX") end
  return FX.Voice(game, cue)
end

local baseSound = FX.Sound
function FX.Sound(name, ...)
  local h = baseSound(name, ...)
  local game = ns.UI and ns.UI.game
  local t = (game and THEME[game] and THEME[game][name]) or THEME.common[name]
  if t and random() < t[2] then FX.Sfx(game, t[1]) end
  return h
end

local CREATURE = { punch = true, howl = true, grunt = true, gurgle = true, gust = true, thunder = true, laugh = true, gunshot = true, parrot = true, gull = true, cannon = true, roar = true, whelp = true, wings = true, kodo = true, strider = true, queen = true, anvil = true, roll = true, lava = true, eruption = true, jingle = true, firework = true } -- creature sounds: no gap between them and voice lines
ns.VoiceLines = V

local lastVoice = -100
local VOICE_GAP = 3.5 -- seconds between voice lines so they never pile up

-- game: "kettles" / "wolves" / "worgen" / "faire" / "bass" / "heist" / "crew" / "anubis" / "boars" / "murlocs" / "winds" / "treats" / "wanted" / "booty" / "onyxia" / "kodo" / "azshara" / "vault" / "roulette" / "keno" / "dice" / "blackjack" / "firelands" / "smokywood" / "lunar" / "plinko" / "arena" / "pit"; cue: hello, feature, bigwin, bye, or a creature cue (howl, grunt, gurgle, gust, thunder, laugh, gunshot).
-- Returns true if something played.
function FX.Voice(game, cue, force)
  if ns.db and (ns.db.mute or ns.db.noVoice) then return false end
  local set = V[game] and V[game][cue]
  if not set then return false end
  local now = GetTime()
  local isVoice = not CREATURE[cue]
  if isVoice and not force and now - lastVoice < VOICE_GAP then return false end
  for g = 1, #set do
    local group = set[g]
    local start = random(#group)
    for k = 0, #group - 1 do
      local id = group[(start + k - 1) % #group + 1]
      local ok = PlaySoundFile(id, "Dialog")
      if ok then
        if isVoice then lastVoice = now end
        return true
      end
    end
  end
  if set.synth then FX.Sound(set.synth) return true end
  return false
end
