# Changelog

Release notes, newest first. Downloads are on the [Releases page](https://github.com/MezzoSplash/gevechtspel2/releases).

**v0.12.0** — Mooier beeld: diepere schaduwen, rook en stof op de maps, en water dat beweegt.

**Licht en schaduw.** In hoeken, onder afdakjes en langs muren zie je nu duidelijk **meer diepte**. De schaduw van de zon is scherp bij het voorwerp en wordt **zachter** verderop. Dat zie je op Hoog en Ultra. Plekken op Foundry, Rooftops en Townhouses die in de schaduw bijna zwart werden, zijn lichter.

**Schaduw onder spelers.** Iedereen heeft nu op elke stand een **schaduwvlek** onder zich, ook op Laag. Springt iemand, dan wordt de vlek kleiner en lichter. Hij verraadt niemand: je ziet hem alleen als je het lichaam en die plek zelf ook kunt zien.

**Nieuwe stand: Ultra.** Die staat onder Instellingen > Graphics, boven Hoog, met de scherpste schaduwen en de meeste diepte. Ultra vraagt een **sterke videokaart**. Hoog blijft de standaard, en wat jij had ingesteld blijft staan.

**Rook, vonken en stof.** Uit schoorstenen komt **rook**, bij het gloeiende metaal op Foundry springen **vonken** weg, en in het zonlicht zweeft **stof**. De rook hangt buiten de map of boven de daken, zodat niemand zich erin kan verstoppen. Op Laag zie je minder rook en geen vonken of stof.

**Water.** Het kanaal op Townhouses heeft nu **rimpels** die langzaam bewegen en de lucht weerspiegelen. Schiet je erin, dan geeft dat geen vonken meer.

**Kogelgaten.** Die blijven nu **18 seconden** zitten in plaats van 2, en vervagen op het eind.

**Maps.** Details op Quay, Skyline en Townhouses staan nu waar ze horen: bolders en touwen langs de kade, brandtrappen en ramen tegen de muur, watertanks op hun poten. Het gaat alleen om decor. Muren en looproutes zijn gelijk gebleven.

**Haperingen?** Hoog vraagt iets meer van je videokaart dan in 0.11.0. Loopt het bij jou minder soepel, zet Graphics dan op Gemiddeld.

**Updaten is aan te raden, maar niet verplicht.** Het protocol blijft 0.5.30. Spelers met 0.11.0 en 0.12.0 kunnen gewoon samen spelen, ook op een server met de andere versie. Het nieuwe beeld zie je zodra je zelf 0.12.0 hebt. Heb je nog 0.10.0 of ouder, dan moet je wel updaten.

**v0.11.0** — Vier nieuwe killstreaks, afvuren met één toets, en betere hit sounds.

**Killstreaks.** Een streak die klaar is vuur je nu met **één toets** af: **3**, **4** of **5**. Je hoeft niet meer eerst te kiezen en je handen blijven op WASD en de muis. In beeld staat bij elke klare streak zijn eigen toets. Bij LOS haalt diezelfde toets je handen ook weer terug. De toetsen zijn om te zetten onder Instellingen > Besturing (**Streak 1**, **2** en **3**). Had je zelf al iets op 3, 4 of 5 gezet, dan blijft dat zo. Pijltjes en Enter werken nog, en op de controller verandert er niets.

**Nieuwe streaks voor 3 kills.** Naast de UAV kun je nu kiezen uit twee andere. **Crystal Shield** geeft 50 armour bovenop wat je al hebt, met een schildplaat erbij dus tot 90. Je ziet het kristal om iemand heen draaien en stuk voor stuk afbreken. Het blijft tot het stuk is of je doodgaat. **Blackout** geeft de vijand 20 seconden ruis op de minimap en haalt hun UAV uit de lucht. Bots gebruiken het schild ook.

**Meteor, voor 5 kills.** Je schiet omhoog, kiest binnen ongeveer een seconde een plek en slaat daar in. Met de **vuurknop** ga je meteen, anders ga je vanzelf als de tijd om is. In de lucht kunnen ze je gewoon raken, en iedereen ziet kort van tevoren waar je neerkomt. Onder een laag plafond of met de vlag of bom start hij niet en houd je de streak.

**Gravity Bomb, ook voor 5 kills.** De streaktoets gooit hem meteen in je kijkrichting. Waar hij landt trekt hij vijanden binnen 7 meter 2 seconden naar zich toe, en dan ontploft hij. Muren houden hem tegen. Sta je aan de rand, dan kom je weg met een sprint, een dive of je grapple. Van je eigen bom kun je ook schade krijgen. Bots gooien hem ook.

**Killcam.** Een kill met **LOS** of **RCXplodie** zie je in de killcam nu zoals de killer hem speelde. Je vliegt mee met de handen tot de klap en ziet zijn lichaam erachteraan komen, of je rijdt mee met het autootje tot het ontploft. Bij een **Meteor** ga je mee omhoog en zie je de ring waar hij landt, en bij een **Gravity Bomb** zie je de bom vliegen, trekken en ontploffen. **Crystal Shield**, **Overdrive** en de **UAV** zijn ook in beeld. De naam van de streak staat naast de kill.

**Hit sounds.** Alle geluiden van een treffer zijn nieuw: droger, korter en beter te horen door je eigen vuur heen. Een treffer op het **lichaam**, een **headshot** en een **kill** herken je zonder te kijken, en een kill met een headshot heeft een eigen klap. Raak je alleen **armour**, van een schildplaat of Crystal Shield, dan hoor je dat ook. Een mes en een klap met de kolf klinken nu verschillend. Bij snel vuur kappen de geluiden elkaar niet meer af.

**Leeg magazijn.** Bij je laatste kogel hoor je de slede of grendel **open blijven staan**, en de laatste paar kogels ervoor tikken al wat holler. Schiet je met een leeg wapen, dan **klikt** het één keer per druk op de knop, ook tijdens het herladen. Elk soort wapen heeft zijn eigen geluid.

**Let op: iedereen moet updaten.** Het protocol gaat van 0.5.28 naar 0.5.30, voor de nieuwe streaks en de hit sounds. Spelers met 0.10.0 en 0.11.0 kunnen **niet** samen spelen: een server weigert een speler met de andere versie. Server en spelers moeten dus tegelijk over.

**v0.10.0** — Bewegen voelt beter: vloeiender beeld, een echte slide, en veel minder tekst in beeld.

**Beeld.** Op een scherm van meer dan 60 Hz beweegt je beeld nu **vloeiend mee**, ook op 144 of 240 Hz.

**Slide.** Glijden vanuit een sprint geeft een **zetje** en brengt je veel verder: ongeveer 9 meter in plaats van 2,6. Je kunt onderweg licht bijsturen. Bergaf ga je steeds harder, bergop rem je af. Druk je net voor je landing op hurken, dan glijd je meteen door.

**Springen en klimmen.** Mis je een rand op een haar na, dan **trek je jezelf op** en houd je je vaart. En een sprong die net te laat komt, vlak nadat je van een rand loopt, **telt nu nog mee**.

**Gevoel.** Springen, duiken, wallrun, muursprong en slide hebben elk hun **eigen geluid**, ook bij andere spelers. Tijdens een slide helt je beeld licht mee. Speel je met een controller, dan trilt die bij een landing, muursprong en grapple. Uitzetten kan onder Instellingen > Besturing > Trilling.

**Eindscherm.** Na een potje zie je wie er won, de eindstand en je beste trick. Het scorebord springt **niet meer vanzelf open**: houd TAB ingedrukt (controller: Back) wanneer jij het wilt zien.

**Tekst in beeld.** Er staat veel **minder tekst** op je scherm, en wat er staat is korter. Dat geldt tijdens het potje, als je dood bent, meekijkt of pauzeert, in Trials, en in het menu en de instellingen. Nederlandse teksten die werden afgekapt, passen nu.

**FPS-teller.** Die staat voortaan standaard uit. Zie je hem nog, dan staat hij bij jou opgeslagen: zet hem één keer uit onder Instellingen > HUD > Prestatie-overlay.

**LOS.** Raak je iemand met de vliegende handen, dan **komt je lichaam nu echt mee** naar die plek. Eerst bleef het meestal staan. Je landt ook niet meer aan de andere kant van een dunne muur.

**Ook opgelost.** Het achtergrondgeluid van de maps speelt nu helemaal af. Eerst sprong het halverwege terug naar het begin.

**Updaten is aan te raden, maar niet verplicht.** Spelers met 0.9.0 en 0.10.0 kunnen gewoon samen spelen, ook op een server met de andere versie. De nieuwe slide en het optrekken krijg je pas als je zelf 0.10.0 hebt. De verbeterde LOS werkt voor iedereen zodra de server op 0.10.0 draait.

**v0.9.0** — De maps klinken: elke plek heeft nu zijn eigen geluid, en veel fouten zijn eruit.

**Ambiance.** Elke map heeft een eigen **achtergrondgeluid**: gebrom van de fabriek op Foundry, golven en wind op Quay, stadsgeruis op Rooftops, harde wind op Skyline en een rustige straat op Townhouses. Daarbovenop hoor je losse geluiden uit de plek waar ze vandaan komen, zoals een pers, een krakende tros, een airco, een liftmotor of een radio achter een raam. Binnen en in stegen **galmen** schoten en voetstappen. In de eindfase wordt de omgeving zachter. Onder Instellingen > Audio staat een eigen schuif, **Omgeving**.

**Maps.** Foundry, Townhouses en Rooftops zijn opgeruimd: scheve platen en leidingen die door de muur staken zijn weg. Op Townhouses lopen deuren niet meer door ramen, en fietsen en bootjes zien er weer zo uit. Het gaat alleen om decor. Muren en looproutes zijn gelijk gebleven.

**Gelijkspel.** Staan de teams gelijk als de tijd op is, dan is het nu een **gelijkspel**, ook bij 0-0. Eerst won blauw dan altijd. Dit geldt in Team Deathmatch, Style TDM en Capture the Flag.

**Granaat en mes.** Sta je tegen een muur, dan gaat je worp er niet meer doorheen. En een **werpmes raakt** nu ook een vijand die vlak voor je staat.

**Killcam.** Wie tijdens de herhaling respawnt, komt weer in beeld. Eerst bleef die speler onzichtbaar terwijl zijn schoten doorgingen.

**Online.** Je levenscijfer klopt weer na een hit, herstel of respawn. Wie snel weer weggaat laat geen lege pop achter, je kunt gewoon terug de lobby in, en je heet dan niet meer "(2)".

**Modi.** In **Gun Game** zien anderen na je respawn het juiste wapen, en zonder kills wint niemand op tijd. In **Capture the Flag** telt het scorebord veroverde vlaggen per speler, en een vlag die van de map valt gaat meteen terug. In de **Style Trial** begint de run niet meer opnieuw als je herlaadt: opnieuw beginnen doe je door Backspace (controller: D-pad omlaag) even vast te houden.

**Ook opgelost.** Is je carrièrebestand beschadigd, dan overschrijft het spel het niet meer maar bewaart het een kopie. Speel je in het Engels, dan staan meldingen over vlaggen, wapens en versies nu ook in het Engels.

**Let op: iedereen moet updaten.** Het protocol gaat van 0.5.27 naar 0.5.28, voor het gelijkspel. Een 0.8.0-client zou daar een blauwe winnaar tonen en wordt daarom geweigerd. Server en spelers moeten dus tegelijk over.

**v0.8.0** — Polish: het spel ziet er beter uit en elk schot voelt anders.

**Maps.** Alle vijf maps delen nu één lichtlook: zachtere schaduwen waarin je een speler nog ziet, mist op afstand en wat meer kleur. Townhouses is de nieuwe maatstaf, met eigen kleuren en patronen op de muren en in elke zone een **herkenningspunt**: een hoge schoorsteen in elke steeg en een andere kraan aan de gevel van elke binnenplaats. Zo weet je sneller waar je bent. Het zijn alleen decorstukken: je kunt er niet achter schuilen en ze blokkeren geen zicht.

**Wapens.** De kristalhanden zitten nu echt op de grip en de voorgreep. Elk schot geeft het wapen een **kick** omhoog, sterker bij een revolver dan bij een SMG. Elk wapen heeft een **eigen tracer** (een sniper laat een dik, blijvend spoor, een SMG een dun streepje) en een **eigen mondingsvlam**.

**Treffers.** Raak je een speler, dan spatten er ijssplinters in zijn kleur. Een kogel in de muur geeft per oppervlak eigen stof, vonken of splinters, met een **eigen inslaggeluid** voor steen, metaal en hout. Vliegt een kogel vlak langs je hoofd, dan hoor je hem **fluiten**, uit de richting waar hij langskwam.

**RCXplodie.** De stem zegt nu echt "RCXplodie" en niet meer "RC-XD". Streaknamen staan overal hetzelfde geschreven, en een granaatkill heet in de killfeed "Frag".

Niets hiervan verandert schade, spreiding of hoe snel je iemand neerhaalt.

**Geen verplichte update.** Het protocol blijft 0.5.27, dus een 0.7.0-client kan nog gewoon met een 0.8.0-server spelen. Hij ziet en hoort dan alleen de nieuwe effecten niet.

**v0.7.0** — Online: een serverlijst, wereldranglijsten in Trials, kijken zonder te spelen, en het spel in het Nederlands.

**Online serverlijst.** Het Join-scherm haalt de servers die online staan op bij de master server en toont ze als rijen met hun eigen status en ping. Een dedicated server meldt zich vanzelf aan (`--private` houdt hem eruit); een host die zelf een potje start, kiest op het Host-tabblad "List online". Lukt de master niet, dan zegt het scherm dat en werkt de rest zoals voorheen.

**Trials op alle vijf maps**, met drie lijnen per map en elke dag een **dagelijkse uitdaging**. Op de master staan nu **wereldranglijsten**: per lijn en per dag de beste tijd van elke speler, met de geest van het wereldrecord in goud naast die van jezelf. De DAILY TRIAL-kaart op het startscherm toont het wereldrecord van vandaag. Nieuw is ook de **style-trial**: 30 seconden zoveel mogelijk style scoren op doelen. Wie niet online wil, zet het uit onder Settings > Game > Online leaderboards.

**Toeschouwermodus.** Met Watch kijk je mee zonder te spelen: in derde persoon, eerste persoon of met een vrije camera, met scorebord, kill feed en de combo van wie je volgt. Een server heeft standaard twee kijkplaatsen bovenop de tien spelers.

**Nederlands.** De hele interface is er in het Nederlands, met een taalkeuze onder Settings > Game > Language.

Verder: **controller-ondersteuning** (ook Steam Deck), killcam-**clips** bewaren, terugkijken en als video wegschrijven met K, een **career-scherm** met je stats en twaalf uitdagingen, het **kristallen lichaam** dat bij een kill in scherven breekt (het hoofd eerst bij een headshot), **bots** die de grapple gebruiken, eigen geluiden met een licentie- en creditscherm, en een Settings-lijst die boven de Back-knop stopt.

**Let op: iedereen moet updaten.** Het protocol gaat van 0.5.25 naar 0.5.27, voor de headshot-breuk en de toeschouwers. Een 0.6.8-client wordt geweigerd.

**v0.6.8** — Een nieuw jasje voor HUD en menu, streaks in de style-modi, en een veiligere server.

De **HUD** is opnieuw ingedeeld. Linksonder staan je HP-balk met het getal ernaast, de gem en je granaten. Rechtsonder staat het wapen dat je vasthoudt, groot met naam en munitie, en je andere wapens als kleine chips. De snelheidsmeter staat vast in het midden onderaan. Alles ligt op één onderlijn en niets stapelt meer op je geweer.

Het **hoofdmenu** heeft vier hoofdkeuzes: Singleplayer, Multiplayer, Settings en Quit. Daaronder staat een Loadout-rij met Classes, Killstreaks, Trials en Tutorial. De map blijft op de achtergrond spelen. De **modi** zijn gegroepeerd per soort: KILLS (TDM, FFA, Gun Game), STYLE (Team, FFA) en GOAL (CTF, Defuse), met een regel eronder die uitlegt wat de modus is. Het hoofdmenu en de moduskeuze werken met controller en pijltjes, van boven naar beneden en binnen elke rij.

In de **style-modi** verdien je je scorestreaks nu met style-punten in plaats van kills. Wie mooi speelt, krijgt zijn UAV of RC-XD. De HUD toont hoeveel punten je nog nodig hebt.

De **server** is strenger geworden. Elke actie die een speler naar de server stuurt wordt gecontroleerd, er is een limiet per IP-adres met afkoelperiode, en joins, vertrekken en weigeringen komen in het serverlog. **Beveiliging:** in 0.6.7 kon de positiecontrole van de server via het posebuffer worden omzeild. Dat lek is dicht. Correcties glijden nu in plaats van te knippen en komen één keer per claim.

Verder: **bots** surfen op alle maps zoals spelers, een host opent zijn poorten zelf via **UPnP**, het eindscherm is rustiger, en een reeks kleine designfixes: de versieregel, de join-uitleg, één donkere Back-knop, KILLSTREAKS overal hetzelfde, de rode naad alleen bij Quit, en de focus na NOT NOW op de tutorialkaart.

**Let op: iedereen moet updaten.** Het protocol gaat van 0.5.24 naar 0.5.25, omdat de streaks in de style-modi anders over de lijn gaan. Een 0.6.7-client wordt geweigerd.

**v0.6.7** — Defuse, een tutorial die je de movement leert, en een eindscherm met je eigen cijfers.

Er is een nieuwe modus: **Defuse**. Twee teams, één bom. De aanvallers pakken de bom op, kiezen een site en planten hem; de verdedigers houden de sites en ontmantelen wat er ligt. De ontploffing is groot genoeg om te voelen, en de tekst in beeld is teruggebracht tot wat je op dat moment moet weten.

Nieuw is ook de **tutorial**, onder Singleplayer en één keer aangeboden bij de eerste start. Eén techniek per stap — sprint, slide, dive met een rol, wallrun, wall jump, surf, grapple — en een checkpoint telt pas als je de techniek echt deed. De prompt toont je eigen toetsen, dus als je herbindt leest hij mee. Aan het eind leer je in drie stappen hoe Defuse werkt (bom oppakken, planten, ontmantelen), en daarna mag je vrij rondlopen om te oefenen.

Aan het eind van een ronde zie je nu je **eigen kaart**: top speed, je langste combo met de tricknamen, je beste trick en hoeveel wallruns, surfs, duiks en rolls je deed. De lobby krijgt daarnaast twee awards: de beste trick en de meeste trick-kills.

De **HUD-speedlines** komen van Sqorchtech (PR #420) en kregen het ijsaccent van de HUD; spelers die hard gaan lichten op met een gloed langs de naden van hun kristallen lichaam en laten een korte trail achter, zodat je van verre ziet wie er op snelheid is.

**Trials** is nagelopen: de lijnen kloppen weer, de klok telt eerlijk en je ziet tussentijden. De toetsen zijn herbindbaar geworden — `R` opnieuw en `N` volgende lijn — en `T` is weer chat. De killstreak-keuze wisselt nu bij gelijke kosten en laat zich op de HUD zien, de rondecountdown staat boven het richtkruis, en de grachtenrij is uit het surfdak van Townhouses gehaald zodat de surfroute weer vrij ligt. Het hoofdmenu is opgeschoond.

**Let op: iedereen moet updaten.** Het protocol gaat van 0.5.23 naar 0.5.24: Defuse brengt een nieuwe modus, eigen rondes en de bom over de lijn. Een 0.6.6-client wordt daarom geweigerd in plaats van een modus te zien die hij niet kan spelen.

**v0.6.6** — Townhouses heeft nu echte grachtenpanden.

De kade langs het water was een rechte baksteenmuur met een paar ramen erop. Nu staat er een rij losse Amsterdamse panden: elk met zijn eigen breedte, hoogte, gevelkleur en geveltop — trap-, hals-, klok- of lijstgevel — met zadeldaken, kroonlijsten, deuren met stoepjes, keldergangen en hijsbalken. De ramen zijn hoog en smal, met witte kozijnen, middenstijl en tussenlat; een deel brandt 's avonds warm.

Die aankleding loopt nu over de hele gracht: beide kadeblokken én de wanden langs het water, van de ene oever tot de andere. Ook de steeg achter de huizen heeft achtergevels gekregen — kleinere ramen, dichte deuren en regenpijpen — in plaats van twee kale muren.

De teamkleuren blijven overal in één oogopslag herkenbaar: blauw aan de zuidkant, oranje aan de noordkant, alleen op deuren en luiken. Geen enkel pand is zelf oranje of blauw.

Alles is aankleding: het relief blijft binnen 10 cm, er staan geen onzichtbare muren in de weg en de loop-, wallrun- en surfvlakken zijn precies zoals ze waren.

**Let op: iedereen moet updaten.** Het protocol gaat van 0.5.22 naar 0.5.23, omdat de nieuwe panden wél collision hebben — een kogel moet raken wat je ziet. Een 0.6.5-client wordt daarom geweigerd in plaats van door de gevels heen te lopen.

**v0.6.5** — Alle vijf de maps in een nieuwe, warme stijl.

Townhouses, Foundry, Rooftops, Quay en Skyline zijn opnieuw aangekleed: een lage warme zon met een warme horizon, nevel die bij de kaart past, en per map eigen textuurwerk dat we zelf genereren (baksteen, dakpannen, roest, vuurvaste steen, havensteen, havenplanken, beton, staal, glas). Alles in dezelfde familie, maar elke kaart houdt zijn eigen karakter: een gracht met trapgevels, een gieterij met ovens en leidingen, daken met schoorstenen en watertanks, een haven met bolders en fenders, een stad met brandtrappen en verlichte ramen in de diepte.

Townhouses heeft nu echte gevels: ramen met kozijnen, deuren, dakranden en trap- en halsgevels, alleen op vlakken die vrij uitkijken. Foundry kreeg leidingen met ventielen, kettingen uit de kranen, gloeiend heet metaal bij de oven en gevaarstrepen langs de gietlijn. Rooftops heeft dakkapellen, schoorstenen met potten, watertanks en ventilatoren op de units. Quay kreeg bolders, fenders, trossen, pallets en kisten langs de kade. Skyline heeft brandtrappen, watertanks, antennes en neon in de diepte.

De teamkleuren blijven overal in één oogopslag herkenbaar: de teamwanden en de accenten eromheen zijn de enige plekken met die kleuren, en geen enkel terugkerend object (schoorsteen, tank, container, bolder) is oranje, zalm of crème.

Ook meegenomen: de ghost van Trials wordt nu met de juiste lengte gelezen, en de map-texturen gebruiken mipmaps en anisotropisch filteren, zodat er geen moiré of wervels meer in de steen zitten.

**Wél compatibel met v0.6.4** (NET_VERSION blijft 0.5.22): er is niets nieuws op het netwerk. Een 0.6.4-client kan gewoon meespelen op een 0.6.5-server.

**v0.6.4** — Trials: oefen je movement op tijd, met een ghost van je beste run.

In het menu onder Singleplayer staat nu TRIALS. Op Townhouses liggen drie lijnen klaar: Kade (langs de oostkade, over de ophaalbrug, terug langs de westkade), Brug (kort en fel heen en weer) en Ommeland (een ronde om het midden). De klok start als je de start verlaat, alleen de volgende checkpoint telt dus overslaan kan niet, en `R` start opnieuw, `T` pakt de volgende lijn, `Esc` gaat terug naar het menu. Je snelste tijd per lijn blijft bewaard en je rijdt tegen een doorschijnende ghost van die run. Val je in het water, dan zet de baan je terug op je laatste checkpoint en loopt de klok door: het is een oefenbaan, geen straf.

Wallruns voelen duidelijker: aan de muurkant komt een ijzige gloed op, die zwakker wordt in de laatste seconden en met Overdrive blijft staan.

De HP-gem in de HUD laat zien wat je net kwijt was: de rand krimpt met een korrelige tik mee en groeit daarna rustig terug. Een klap maakt hem nooit langer dan je levens op dat moment.

Bots: de wallrun-routes worden nu betrouwbaar geladen (geen bots meer die bij de start blijven staan) en ze horen schoten op speltijd in plaats van op de klok van de machine.

Townhouses ziet er een stuk minder als een blockout uit: baksteen, dakpannen en keien op grotere schaal, ramen met kozijn alleen op gevelvlakken die vrij uitkijken, dakranden en lantaarnpalen langs de kade. De teamkleuren aan de wanden blijven zoals ze waren.

**Wél compatibel met v0.6.3** (NET_VERSION blijft 0.5.22): er is niets nieuws op het netwerk, dus een 0.6.3-client kan gewoon meespelen op een 0.6.4-server. Trials is solo en gaat niet over de lijn.

**v0.6.3** — Kies je eigen killstreaks, met twee nieuwe op 7 kills: LOS 2.0 en Overdrive.

Je kiest zelf tot drie killstreaks in een tegelraster in het menu (onder Classes): UAV (3), RCXplodie (5), en op 7 kills LOS óf Overdrive. Kills tellen per leven, doodgaan zet de teller terug.

LOS 2.0: je handen gaan los van je lichaam en vechten zelf, 8 seconden lang. Een treffer is dodelijk en geeft +3 s, tot drie kills achter elkaar, met een korte magnetische uitval naar je doel en één dash per LOS (rechtermuisknop). Je lichaam staat zolang in een cocon en krijgt maar de helft van de schade. Elke kill in de ketting levert style op.

Overdrive: 10 seconden 25% sneller, wallruns zonder tijdslimiet, duiken zonder cooldown en de shank-uitval op elk wapen. Kills tellen dubbel voor style en geven +2 s, tot 16 s. Iedereen ziet de roze gloed en het spoor en hoort hem aankomen. Bots gebruiken hem ook.

De killcam laat nu zien wanneer de schutter richt (inzoomen, en bij de sniper de scope) en het grapple-touw van schutter en slachtoffer.

Geluid: alle geluiden zijn per groep genormaliseerd, schoten van anderen zijn beter te horen, en elk wapen heeft een verre laag en twee extra schotvarianten.

Bots: shank-bots op Hard staan niet meer stil om te "herladen", en een flanker loopt niet meer doelloos om je heen.

Intern: bot_brain.gd en killcam.gd zijn opgesplitst in kleinere bestanden (#317), zonder gedragswijziging (replay-test ongewijzigd).

**Niet compatibel met v0.6.2** (NET_VERSION 0.5.22): de killstreakkeuze, LOS 2.0, Overdrive en het meesturen van ADS zijn nieuw op het netwerk, dus een 0.6.2-speler wordt geweigerd. Werk server en clients samen bij.

**v0.6.2** — Richten werkt nu bij elk wapen dat ervoor gemaakt is.

Rifle, pistool, revolver en slug hebben ADS: rechtermuisknop zoomt in op het ijzeren vizier en maakt het schot nauwkeuriger (rifle 0,35° → 0,21°, pistool 0,55° → 0,36°, revolver 0,25° → 0,18°, slug 0,30° → 0,18°). Het vizier staat bij elk wapen recht onder het richtkruis in plaats van ernaast of eronder, en de sniper-scope staat weer in het midden. De SMG kijkt door zijn vizier in plaats van tegen de achterkant van zijn eigen kolf. Shotgun en shank hebben bewust geen ADS.

**Compatibel met v0.6.1** (NET_VERSION 0.5.21): er is niets aan het netwerk veranderd. Richt je met 0.6.2 op een 0.6.1-host, dan rekent die host je spreiding nog op de oude manier.

**v0.6.1** — Netcode die hoge ping verdraagt, en drie dingen die niet deden wat ze moesten.

Met een hoge ping of packet loss zweven en schuiven andere spelers niet meer. Elke pose komt met de zendtijd van de afzender binnen en wordt over een buffer geïnterpoleerd, dus een schokkerige verbinding geeft geen pawns meer die vooruit razen, stil blijven staan of de lucht in hangen. Er zit een klein netwerkpaneel in de HUD (ping, packet loss, buffer) dat je met een schakelaar aanzet.

Bots kruipen niet meer de hele wedstrijd over de kaart. Een duik werd nooit afgesloten, dus een bot die één keer dook bleef gecrouched lopen tot hij doodging. Ze duiken en rollen nu weer en lopen gewoon rechtop.

De shank raakt weer. De lunge liep altijd de volle 2,5 m, ook als de tegenstander vlak voor je stond, en de treffer werd vanaf het eind van die stap bepaald: je stak dus voorbij alles wat dichterbij stond. De steek kiest nu eerst een doel, de stap stopt vlak ervoor, de treffer telt langs het hele pad en de kegel is even ruim als die van de bash (40° in plaats van 28°). Sprintend raak je van dichtbij tot ongeveer 4,5 m.

Intern: de killcam is opgesplitst in kleinere stukken (#317, #368), er is een vaste replay-testrun per kaart (#250, #369), de MVP-killcam gaat naar de grootste combo (#358) en de bouwversie staat naast het protocol in het menu en de serverlijst (#356).

**Niet compatibel met v0.6.0** (NET_VERSION 0.5.21): poses dragen nu de zendtijd van de afzender en de pose van een bot bevat ook zijn slide, dus een 0.6.0-speler wordt geweigerd. Werk server en clients samen bij.

**v0.6.0** — The guns have real models now.

The knife, rifle, LMG, pistol, revolver, shotgun, slug and sniper are proper models with their own fire animation and their own muzzle flash, instead of the low-poly placeholders. Tracers leave from the muzzle of each model, and the flash shows in the killcam too. The SMG already had its model.

The frag is a crystal: a cut olive gem with a fuse band that tumbles through the air, trails a thin streak when thrown hard, and pulses faster and turns red in the last 0.4 s before it goes off. In team modes its cap glows in the thrower's team colour. The blast bursts into crystal splinters with a ring that runs out to the edge of the splash radius, so you can see how far it reaches.

The game starts on the G2 logo instead of the Godot logo, and the logo is the window and taskbar icon.

The server's position corrections reach players again. When the server refused a jump it could not believe, or pulled someone out of the void, the correction never arrived, so a player could stay where the server said they were not. Under the hood the biggest scripts were split into smaller pieces; nothing should play differently because of that.

**Compatible with v0.5.20** (NET_VERSION stays 0.5.20): nothing new goes over the wire, so 0.5.20 and 0.6.0 play together. A 0.5.20 server still sends no corrections; update the server to get them.

**v0.5.20** — A grapple, and two maps rebuilt for the way the game moves now.

Hold the grapple key (V or Mouse 4, rebindable) and a rope shoots from your left hand to whatever you aim at, up to 32 m away, and pulls you there hard: up to 22 m/s, upward too. Let go and you keep every bit of that speed, so the release is the move: grapple into a wallrun, off a roof into a dive, across a gap into a surf. It ends when you let go, arrive, lose the line or wallrun or dive, and it is ready again 3 s after you fire it. Everyone sees your rope and your reaching hand. A kill on the rope or just after letting go is a GRAPPLE KILL, and a pull counts as a combo move.

Foundry is a real foundry now. A casting hall stands in the middle with a cupola furnace whose stack rises through the skylight; the hall roof is high ground you reach by ramp or grapple, and the furnace splits it in two. Each team has an ore bunker by its dock with a long surf down the outer wall into the other team's back lane, two speed strips on the way. Ladles hang from two crane runways to grapple to, and the yard is containers, a shed, the water tank, a sand heap, ingots and moulds instead of loose crates.

Townhouses is a Dutch canal street. A canal runs down the middle, three metres below the quays: wallrun the quay walls, take the steps down, hide behind the boats. Each team's row of canal houses has a steep tiled roof that is a surf from your own end to past the middle, with two strips; a ramp up the back alley takes you onto it. A drawbridge under a tall steel portal is the middle of the map and the anchor everyone grapples to.

A new class: Shank. A knife as your primary, a pistol and one frag. Holding the knife you sprint about 14 m/s; a stab is 50 from the front and 100 from behind, and at sprint on the ground a stab lunges you 2.5 m forward. Bots can draw it too. In Gun Game a shank kill sets the victim back, like the bash.

The crouch is a squat now instead of a torso sticking out behind the legs. Bots take the wallrun routes on all maps and actually run the wall when they take one. The main menu plays "Reload", a new song made for the game.

**Not compatible with v0.5.19** (NET_VERSION 0.5.20): the grapple rope is synced, Foundry and Townhouses have new collision and the shank is a new weapon, so a 0.5.19 peer is refused. Update server and clients together.

**v0.5.19** — The UI is cut from the same crystal as the characters. Every menu piece, button and HUD slot is a shard now: a rectangle with four unequal chamfered corners, flat facets and a glowing seam along one edge that carries the meaning (team colour on scores and the kill feed, ice on what is selected or ready). Smoke glass is the idle material, pale shell is what you have selected or are holding, and the old amber is gone; gold stays for trick rewards only.

A speed meter sits right above your health: your horizontal speed as a big number, with the shard's bottom seam filling up to 24 m/s and a notch at sprint speed, so you see at a glance whether a carry, dive or surf is paying off. Past sprint the number turns ice, and a small chip names the move you are in (WALLRUN, DIVE, SLIDE or SURF). It hides while you are dead and in the final killcam. The combo meter moves up when the stack under it would cover it, which already happened at 720p.

The screens follow the new look, not only the colours. The main menu has a wordmark with a crystal mark, a hint inside each button and a red seam on Quit. The pause menu shows the score as three shards around the clock (team colours in team modes, you against the leader in free-for-all) above a centred column of buttons. Settings show the open tab's name as the page title, put all six tabs in one row, and give the sliders a glowing fill and a diamond grabber. Kill feed rows sit on a shard with the killer's colour on the edge.

Your resolution stays put with two monitors. The game used to measure the saved size against the monitor its window started on and save the result, so with a 1080p primary and a 1440p monitor to play on, a 2560×1440 pick became 1920×1080 on every launch. A pick is now only replaced when no connected monitor can show it.

**Compatible with v0.5.18** (NET_VERSION stays 0.5.16): only menus, HUD and the settings file change, nothing goes over the wire, so 0.5.18 and 0.5.19 play together.

**v0.5.18** — Bots have characters now. Every bot in a match draws one of four from `data/bots/*.tres` in a fixed per-slot cycle — aggressive (closes to about 9 m, slides in from 20 m, breaks off only under 25 HP, throws frags), holder (keeps about 13.6 m, wide tolerance, never throws a frag, breaks off under 55 HP), flanker (will not open fire from the front: it circles for an angle of at least ~70° or comes to 2.5 m point blank, and stops circling after 2.5 s of patience) and chaos (the old numbers). Difficulty still sets how sharp a bot is; the character sets how it fights. Measured mean fighting distance over 10 s: aggressive 9.35 m, chaos 10.92 m, holder 13.63 m.

Bots find and run wallrun walls on their own. Detection is raycast-only, so new or moved walls work without per-map data: a flat face at least 7 m long along the run line, at least 2 m tall, with walkable floor under it and clear space along the run. A bot jumps in at 35°, lets the shared wallrun code run it, and wall-jumps off at 0.9 s or as soon as its target is in sight — never while fighting, sliding, diving or unsticking. The chance per met wall comes from the difficulty (Easy 0, Medium 0.3, Hard 0.7). The old bot wallrun also never applied the wall's gravity sink; it does now, so a bot's run looks like a player's.

Bots follow route hints generated from the map. `data/bot_routes/skyline.json` (43 routes) and `rooftops.json` (59) come from `tools/gen_bot_routes`, which bakes the map and asks the same wall finder the bots use; every route is validated once at load, and a line through world geometry or a point without walkable floor under it is dropped with a warning, so a moved wall can never steer a bot into it. During a hunt a bot takes the longest route that starts within 3 m and brings it closer, presses crouch once on a slide route, and falls back to the normal hunt when there is none; a route without progress for 0.6 s is abandoned.

Under the hood the bot code was restructured for this: state is one `State` enum plus a separate `Route` axis with a single writer (#268, no behaviour change), the pawn roster is built once per physics tick and each bot caches line of sight for 0.1 s (#272: 53–67% fewer rays, and an enemy behind a wall stays visible at most one tick longer). New checks: `check_bot_style`, `check_bot_state`, `check_bot_perf`, `check_bot_wall`, `check_bot_route`.

A Hard bot with an empty gun runs for cover instead of reloading in the open. It picks a spot within 8 m that the enemy cannot see, once, and sprints there; if nothing nearby blocks the shot it runs straight away with its back to them. Easy and Medium still reload where they stand. With one round left and the enemy inside 6 m, Hard closes for a bash instead of starting that reload. Nothing new goes over the wire.

The viewmodel spring no longer throws the gun off screen when a frame runs long. It still takes one step at 60 fps; a longer frame is split into 60 fps steps, and the sideways sway is clamped the way the landing dip already was.

A bot no longer lobs a frag into a ceiling or a door head. The toss is refused when the arc hits the world, the cooldown is not spent, and one higher pitch is tried before giving up. A player's own throw is unchanged.

Falling out of a map sends you back. Every map has a kill height (Skyline stays at -3, the other four at -4, under the floor). Under it you die and respawn on the map, except in the first second after a spawn: then you are put back on that spawn instead of dying twice. The rest of spawn protection no longer swallows that fall, so after the first second you always die and come back. An LOS bash on a crouched target no longer snaps your body through the floor. The landing has to fit a standing capsule and a crouched one, with floor under the feet; otherwise the body stays put.

**Compatible with v0.5.17** (NET_VERSION stays 0.5.16): nothing new goes over the wire — bots are server pawns and the route hints are map data the server reads — so a 0.5.17 client plays on a 0.5.18 server and a 0.5.18 client next to a 0.5.17 one. Everything that changes how a match plays is server-side, so updating the dedicated server is enough to feel it; the viewmodel spring is the one fix a client needs.

**v0.5.17** — Bots only know what they can notice. Below Hard, a bot no longer sees every enemy through the walls: it knows someone it has seen, someone who shot it, or a shot it heard within its hearing range (Easy 10 m, Medium 22 m), it walks to the last place it knew them for its memory (Easy 4 s, Medium 8 s), and when that spot is empty or the memory runs out it forgets them and patrols the navmesh instead of standing at the spawn. A heard shot is placed a few metres off, so a bot that only heard you comes looking near you, not at you. Hard keeps the old omniscience, so the top difficulty plays exactly as before. `NET_VERSION` stays 0.5.16: bots are server pawns, nothing new goes over the wire.

And a reload of another player plays the gun they actually hold: The index that rides `sync_reload` was the shooter's slot index (their class: primary/secondary) while the receiver read it as an armory index, so on a Breacher's screen everyone else's shotgun did the rifle's magazine reload, and a Runner's revolver did the magazine instead of the cylinder. The sender now puts `Weapon.reload_wire_index()` (the armory index) on the wire, the receiver falls back to the gun the pawn is holding when the index names no gun this build knows, and `check_reload_style_sync` walks every class and every slot on both ends of the contract. `NET_VERSION` stays 0.5.16: only the animation on another player's body changes, gameplay and protocol do not.

**Compatible with v0.5.16** (NET_VERSION stays 0.5.16): nothing new goes over the wire, so a 0.5.16 client can play on a 0.5.17 server and a 0.5.16 client next to a 0.5.17 one. The server is what changes the bots, so only the dedicated server has to be updated to see it. Under the hood the big files were split further (shared/style_track.gd, shared/hud_layout.gd, scripts/hud/notice_layer.gd) with no behaviour change, and three headless checks that used to pass only on their retry are deterministic now.

**v0.5.16** — A landing roll can no longer be cut by a jump: the first `ROLL_JUMP_LOCK` (0.3 s) of the roll refuses it and holds the press in the jump buffer, and jumping out of the roll drops the horizontal speed to sprint instead of carrying the dive's 15 m/s, while rolling the roll out still pays `ROLL_CARRY`. Slide-dive and wall jump are unchanged. No protocol change.

A carry can be steered now. At surf or strip speed the old code only added speed along the wish direction, so the forward speed stayed and a held key bent the path sideways: it felt like ice. The velocity is turned toward the wish direction at `CARRY_TURN_RATE` (7 rad/s) with its speed kept, holding the opposite way brakes on `CARRY_COUNTER_FRICTION` instead of turning, and the last `CARRY_FADE` (0.6 s) of the `CARRY_TIME` 2.5 s ramps the friction back up to ground friction while accelerate refills toward wish speed in the same tick — so a carry you run out hands over at sprint and never dumps you at walking speed (playtest). A landing roll steers the same way at `ROLL_TURN_RATE` (3.5 rad/s). Local movement only, no protocol change.

Reloading looks like the gun you hold. Each weapon names a style in its `.tres` — mag (rifle, SMG, pistol, LMG), shells (shotgun, slug), cylinder (revolver) or bolt (sniper) — and `scripts/reload_anims.gd` plays it as keyframed curves on the reload's own timing: the mag style rolls the gun 35° on its side, drops the spent magazine, seats a fresh one and pulls the charging handle (the LMG hinges its feed cover open first); shells loads one round per missing shell and ends with a pump; the revolver rolls 70° over, flicks the cases out and closes with a spin; the sniper comes up, works the bolt and seats a clip. The magazine, shell and cover are procedural crystal blocks and the left hand is the first-person crystal hand, so no new assets. The reload timing and the ammo are unchanged, and this half is first person only: the third-person hand and the sync to other players come next.

And everyone else sees it. A reload start is synced on the cosmetic channel, so a reloading pawn's body plays the same style and pulls its left hand off the gun to the mag, and the killcam does the same for the ghost. **Not compatible with v0.5.15** (NET_VERSION 0.5.16): a 0.5.15 client shows no reload on anyone else, so everyone must update, including the dedicated server.

The final killcam is cut around the play. It no longer starts a fixed five seconds before the death: it starts at the beginning of the run that ends in the kill — a wallrun chain, a dive, a slide — and fast-forwards the stretches where nothing happens behind a VHS speed-up look (scanlines, a rolling tracking band, tape noise, a `>> SP` camcorder marker), so the replay is the combo and not the walk to it. Only events the killer or victim is part of count as action, so a busy bot match does not glue the whole clip together. A kill with nothing behind it is cut to two and a half seconds instead of shown in full, and the replay is fitted to the wall clock: earlier footage fills the time as tape and the rest stretches the kill's slow motion, so there is no long freeze at the end — and a long chain is sped up to fit instead of being cut off before the kill, which used to happen when the server unlocked while the replay was still running. The combo payout climbs in the top bar and lands exactly on the shot, the kill gets a Tony Hawk "landed" sting on top of the hit sound (with the special sting for a big combo), and the clip ends holding the last frame for at most a beat. Local replay only, no protocol change.

**v0.5.15** — The pickups are on every map: Foundry, Rooftops, Quay and Skyline get the same three pads as Townhouses (Extra Messen, Schildplaat, Herstelkern), placed against each map's geometry and verified by a new check that bakes the navmesh and walks from a spawn to every pad. **Not compatible with v0.5.14** (NET_VERSION 0.5.15): a 0.5.14 client knows no pads outside Townhouses, so everyone must update, including the dedicated server.

**v0.5.14** — Map pickups: three server-authoritative pads on Townhouses (Extra Messen, Schildplaat, Herstelkern) with the spec's effects and respawn times, armour that absorbs damage before HP and shows as a thin bar above the HP bar, a procedural plinth/ring/floating-crystal look per type, a radial respawn fill, and a HUD popup that says what happened ("MESSEN +2", "SCHILD", "+45 HP") with the knife counter blinking. A pickup stays put when it would do nothing. **Not compatible with v0.5.13** (NET_VERSION 0.5.14): two new state RPCs and an armour field on the hurt broadcast, so everyone must update, including the dedicated server.

**v0.5.13** — The character finally reads as a character: the crystal figure has legs (thigh and shin, hips at 0.80 m instead of stumps under the torso), arms from the shoulders to the hands on the gun, and a real crouch that folds at the hips and knees instead of squashing the torso flat. Reloading is animated and timed on each weapon's own reload time, in the viewmodel and on the body. A knife throw is visible to everyone now (wind-up and follow-through) and so is a landing roll, including in the killcam, which also records the throw and the reload. Hit confirm has weight and climbs with the combo: a low thump under body hits, a sharper and higher headshot with a transient above it, a special tick at the top of the ladder, and a limiter on the UI bus so five layers at a kill do not close the mix up. The perf overlay stops blaming the GPU for a V-Sync wait (it reads [vsync] on the refresh interval and otherwise uses the engine's measured GPU time), and Settings > Graphics > Renderer picks Auto / Forward+ / Mobile / Compatibility, which restarts the game once. Skyline's spawn baffles reach past the outer spawn columns and the tower sign is 2.2 m wide, so no spawn sees the other team's spawn any more. **Not compatible with v0.5.12** (NET_VERSION 0.5.13): Skyline's collision changed, so everyone must update, including the dedicated server.

**v0.5.12** — A performance overlay you can configure: Settings > HUD > Perf overlay now picks Off / FPS / FPS + frame time / Full, and Full adds the frame's CPU time, physics time, draw calls, primitives, the renderer and the GPU name with a [cpu]/[gpu] hint, so a low frame rate says which side is behind. Settings > Graphics > Renderer picks Auto / Forward+ / Mobile / Compatibility — Godot cannot switch renderer while running, so a real choice restarts the game once (never on a dedicated server, never headless, never twice). The other three maps get a movement pass: Rooftops has two 4 m skybridges at 6 m between the block roofs (the court parapet opens where they land), Foundry has two 18 m wallrun walls along the hall roof's skylight edges, and Townhouses has a wallrun alley on each side of the mid plaza. Every map now has a navmesh check (`check_rooftops`, `check_foundry`, `check_townhouses`). **Not compatible with v0.5.11** (NET_VERSION 0.5.12): the three maps' collision is new, so everyone must update, including the dedicated server.

**v0.5.11** — The HUD stops stacking its own text: the match clock, the standing/CTF line and the streak popup now sit in one column instead of on top of each other, the scorestreak column moved under the minimap (it sat across it below 1080p), the presence feed sits above the chat instead of behind the popup, and the round notice and RELOAD are rows of the bottom bar instead of floating over the HP bar. The menu picks map and mode as chips — every option on screen, the current one amber, a tooltip per chip, CTF greyed out with the reason — instead of dropdowns, and the dropdown theme (also Settings and the server list) is rebuilt; the Multiplayer Join tab no longer lists the host's match rows. Team modes ask for bots per side: "Bots with you" and "Bots against you", so two of you can face ten bots, and a friend joining no longer trims the enemy bots away (listen host and solo; a dedicated server keeps the old balancing). Skyline is rebuilt for movement: roofs 40-90% larger, every connector a 5-6 m ramp deck, a straight 30 m spawn spine that ends in a wallrun wall, a 13 m wallrun alley on the east roof, a 10 m x 20 m surf street with a drop-in pad you can walk to, and three catch ledges that turn a missed jump into lost height instead of a death. **Not compatible with v0.5.10** (NET_VERSION 0.5.11): Skyline's collision is new, so everyone must update, including the dedicated server.

**v0.5.10** — The network messages are split over three channels (gameplay, cosmetic, state) instead of sharing one. On a lossy connection a shot, a weapon switch or a hit no longer queues behind the kill feed, the score or a radar recharge, which is where the input lag in a fight came from. Skyline's tower hatch is 3.8 x 5.6 instead of 3 x 4.4, so sprinting down the tower stairwell no longer means threading a hole exactly as wide as the stair. The headless suite has no known failures left and runs two route checks again (`check_quay`, `check_skyline_walk`). **Not compatible with v0.5.9 and older** (NET_VERSION 0.5.10): everyone must update, including the dedicated server.

**v0.5.9** — A tactical reload works again. The server-side magazine check from v0.5.8 only accepted a fresh magazine when it had counted the old one empty, so pressing R with rounds left (the normal way to reload) made it refuse every shot for the rest of the round: you fired, the ammo went down, and nothing ever registered. A new magazine now only needs the reload time to have passed since your last shot, which still caps the fire rate. **Compatible with v0.5.8** (NET_VERSION stays 0.5.8): only a dedicated server has to update, clients can stay on v0.5.8.

**v0.5.8** — New **LOS** scorestreak (7 kills, slot 2): your hands leave your body and fly on their own for five seconds, no gravity, and you bash from up there. One bash from the hands is a kill, and a landed bash snaps your body to the hands and ends the streak, so LOS is a way to get somewhere you cannot walk to. A snap from 25 m or more pays LOS LONG (350 style). The streak key again brings the hands back early without a snap, a thin bar under the crosshair shows the window, enemies hear the hands leave, and the landing looks for a free spot when your body does not fit under them. Bots never bank LOS. Also since v0.5.4: the server checks what a client claims — position (no teleporting), tricks (no free combos) and the magazine (no infinite ammo); bots slide, wallrun and dive through the same movement code as you; the TTK balance is revised and every weapon feel number lives per gun in `data/weapons/`; the bot combo leak on your screen and the stacking landing dip are gone. **Not compatible with v0.5.4 and older** (NET_VERSION 0.5.8): everyone must update, including the dedicated server.

**v0.4.3** — New Tony Hawk style combo sounds (a turntable scratch per trick that rises with the combo, a rewind and drum hit for wall and dive moves, a scratch and drum fill with a register "ka-chunk" when a kill lands the combo, a record scratch when it bails). The final killcam now shows the biggest single landed combo of the round ("BEST COMBO"). The radar voice lines have a 20 s cooldown per type (the popups still show every time), and new voice lines "Enemy RC-XD inbound" and "Friendly RC-XD deployed". The killcam is longer: 5 s before and 2 s after the kill. **Compatible with v0.4.2** (NET_VERSION stays 0.4.2).

**v0.4.2** — RC-XD kills now earn style (new trick RC-XD KILL, 150). The final "Best trickshot" killcam shows the round's real top kill again, includes COMBO in its tags and shows its points. Surfing holds the combo timer (the bar turns blue). Bot difficulty Easy / Medium / Hard in Solo and Host and via `--bot-difficulty` (default Medium; Hard is how bots played up to v0.4.1). **Not compatible with v0.4.1** (NET_VERSION 0.4.2): everyone must update, including the dedicated server.

**v0.4.1** — Tony Hawk style combos: wallruns, wall jumps, dives, rolls, slides, surfs and long air build a combo with a multiplier and a draining bar; a kill lands it (points × multiplier onto your style), running out of time or dying bails it. In Style TDM/FFA the limit now scales with the round: style per minute × minutes (defaults 25 000 FFA, 40 000 TDM in 10 minutes), so one combo no longer ends the match. **Not compatible with v0.4.0** (NET_VERSION 0.4.1): everyone must update, including the dedicated server.

**v0.4.0** — New movement: wallrun along walls (hold sprint + forward in the air) and wall jump off them; dive out of a slide or in the air, with a roll on landing that keeps your speed. New style tricks: WALLRUN KILL, WALL JUMP KILL, DIVE KILL, ROLL KILL and WALL TO WALL. New modes Style Team Deathmatch and Style Free For All, where the most style points wins (`--mode style-tdm|style-ffa`, `--style 3000`). Host Game map and mode picks stick again, and client logs say CLIENT for peer connects. **Not compatible with v0.3.x** (NET_VERSION 0.4.0): everyone must update, including the dedicated server.

**v0.3.13** — The round start music now begins as soon as the intermission ends, plays through the countdown and fades out 5 seconds into the round. The "Round starting" voice line is gone. The death card also shows the weapon you were killed with (gun name, Grenade, Throwing Knife, Knife or RC-XD). **Not compatible with v0.3.12 or older** (NET_VERSION 0.3.13): everyone must update, including the dedicated server.

**v0.3.12** — Bots use scorestreaks, frags and every gun. Grenades feel smoother online, and an older client is refused instead of half working. Tension music in the last part of a round and calm menu music that starts right away. The multiplayer menu has separate Host and Join tabs, a server list with status, ping and players, Find LAN, and remembers your last server. New style tricks for the LMG and Slug Shotgun, a winner banner at the end of a round, and a separate Enemies volume slider. The round start freeze is greyscale and fades to colour. After you die a card shows the damage between you and your killer. New HUD and a cleaner scoreboard. Dedicated servers get `server-menu.sh`, a guided menu for map, mode, bots, limits and port. **Not compatible with v0.3.10 or older** (NET_VERSION 0.3.12): everyone must update, including the dedicated server.

**v0.3.10** — New map Skyline (city rooftops with height, a surf ramp over the street gap, no more snag on the EastStair) and a fall icon in the kill feed. New guns: LMG and Slug Shotgun. Settings get tabs, key rebinding, crosshair, audio buses and accessibility options. The Tab scoreboard is redesigned with two team panels and K, D and K/D columns. The join menu remembers your last 5 servers. Streak slots, weapon slots, the health bar (green, yellow, red) and class select have a new look. **Not compatible with v0.3.8 or older** (NET_VERSION 0.3.10): everyone must update, including the dedicated server.

**v0.3.8** — New main menu and settings with a shared theme: hover and keyboard/pad focus move together and Esc steps back a screen. Two players can no longer share a name: the server makes it "Name (2)", "(3)" and so on, and an empty name becomes "Player". Dead code and unused assets are gone. **Compatible with v0.3.7** (NET_VERSION stays 0.3.7).

**v0.3.7** — The RC-XD has weight: it accelerates, brakes before it reverses, steers toward the mouse, slides a little in a hard turn, keeps its speed off a kicker, and bounces on landings and walls. Downhill ramps no longer crawl. The blast kills out to about 4.4 m at the chest, the camera stays on the explosion for a second, and the car has its own boom plus a gear whine while you drive. Frags and the RC-XD shove players and cars. Deaths tumble, guns sway (Settings → Weapon sway: Off, Reduced, Full), and shells eject. The 3-kill streak is a 25-second UAV on a minimap at the top left; a dot fades for a second after you lose them. Without a UAV, a shot still marks that spot. **Not compatible with v0.3.5 or older** (NET_VERSION 0.3.7): everyone must update, including the dedicated server.

**v0.3.5** — Quay looks better. An overcast sky lights the map, with AgX tonemapping, soft four-split sun shadows, light SSAO, glow only on muzzle flashes and tracers, and light distance fog from about 35 m that never hides a player. Walls and floors get procedural painted wear and simple patterns (brick, concrete seams, container ribs, roof sheets, asphalt). New Settings → Graphics: Low, Medium or High; Low turns off SSAO, glow, fog and wall detail for the most FPS. Graphics only: same NET_VERSION 0.3.4 as v0.3.4, so v0.3.4 and v0.3.5 can play together. Not compatible with v0.3.3 or older.

**v0.3.4** — Quay is rebuilt. Side lanes run out to the outer wall. Each quay has a two-floor harbour office, a crane spans the dock with a hanging container, and the roof facing the enemy has a 2.4 m screen with two sniper slits. The flank surf starts on the roof, banks through a quarter turn, and runs down the outer wall into the far lane; one clean ride scores LINE ×2. The corner surf hands off into the dock surf for a second LINE ×2, and the middle of the dock is open floor. The SMG has a new viewmodel with a fire animation and muzzle flash. The RC-XD is the RCExplody car, and earning it plays "RC-XD ready for deployment." On the ground you step up lips to 0.32 m. **Not compatible with v0.3.3 or older** (NET_VERSION 0.3.4): everyone must update, including the dedicated server.

**v0.3.3** — Quay cleanup. Doors that looked shut are open, the west wall of each loods has a shoot hole into the stair, and the stair crests no longer have a small step. Floating blocks on the edges are gone. The steel walk is unchanged. **Not compatible with v0.3.2 or older** (NET_VERSION 0.3.3): everyone must update, including the dedicated server.

**v0.3.2** — Surfing a ramp keeps your speed for 4 seconds. A yellow strip at the end of the surfs on Quay, Foundry and Rooftops scores LINE (+100) if you cross it fast, and LINE ×2 (+200) for a second strip in that window. Your team, including you, hears "Friendly radar online"; the other team hears "Enemy radar online". Same NET_VERSION 0.3.0 as v0.3.0 and v0.3.1, so those builds can still join. Not compatible with 0.2.22 or older.

**v0.3.1** — Revolver cylinder and grip sit on the gun. The streak counter stays `STREAK n/5` during radar and while driving the RC-XD. An unused killstreak clears when the next round starts. Every map has 12 team spawns, so a full bot match does not stack on one point. Discord shows that you are playing while the window is open. Same NET_VERSION 0.3.0 as v0.3.0, so 0.3.0 and 0.3.1 can still join each other. Not compatible with 0.2.22 or older.

**v0.3.0** — New map Quay: a dry dock with downhill surfs, a curved corner into the dock, and a steel walk from the quay up to the roof so you can take that corner again. **Not compatible with 0.2.22 or older** (NET_VERSION 0.3.0): everyone must update, including the dedicated server. Release builds are Windows x86_64 and Linux x86_64 only.

**v0.2.22** — Solo and host pick the kill limit, round length and bot count next to map and mode. Esc → Settings no longer crashes mid-match. SMG damage is 10 and falls off from 12 m; the rifle is 34 damage at 390 rpm with a headshot kill out to about 27 m; the revolver needs two headshots; the shotgun is 32 × 12 pellets; the sniper draws no crosshair until you zoom. **Not compatible with 0.2.21 or older** (NET_VERSION 0.2.22): everyone must update, including the dedicated server.

**v0.2.21** — Earned killstreaks stay until you use them. Radar unlocks at 3 kills in one life; RC-XD at 5 (drive the car from its own camera and detonate it). Bots commit to one strafe and flank instead of shimmying; SMG bots burst shorter. Settings save the window, resolution, VSync, FPS cap, FOV, render scale, antialiasing, invert Y and an FPS counter.
