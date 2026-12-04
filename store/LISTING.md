# Upstream - Google Play store listing

Copy each language into Play Console > Grow users > Store presence > Main store listing
(English is the default language; add the others under "Manage translations").
The same texts are in `store/listing/<language>/` as plain files, and all
of them in one table in `store/translations.csv` (one row per language) for
Play Console's "Import translations with AI": upload that file instead of
pasting each language. After changing a text, rebuild it with
`python3 tools/store_translations_csv.py`.

## Graphics (`store/graphics/`)

| Play Console field | File | Size |
| --- | --- | --- |
| App icon | `icon-512x512.png` | 512 x 512, 32-bit PNG |
| Feature graphic | `feature-graphic-1024x500.png` | 1024 x 500, 24-bit PNG |
| Phone screenshots (upload in order) | `screenshots/en-US/1.png` ... `6.png` | 1080 x 1920 |
| Video (a YouTube link) | `build/trailer/upstream-trailer-en.mp4`, made by `tools/trailer/make_trailer.sh` (not in git) | 1920 x 1080, 60 fps, about 30 s |

The screenshots are real game captures with an English headline: the menu,
the walkthrough, a long route, speeding up, brass pipes x5, Valvy playing.
The same set is shown for every language unless a language gets its own.

The video is the trailer at the top of the listing (Play plays it there
without sound, with the feature graphic as its cover). Play takes it only as
a YouTube link: upload the MP4 to YouTube (public or unlisted, not made for
kids, no ads), then paste the video's link into the store listing's Video
field. See DEVELOPMENT.md, "Store trailer".

## Categories and contact

- App category: Game > Puzzle. Tags: puzzle, casual, pipes.
- Website: https://thenakedcat.games
- Privacy policy: https://thenakedcat.games/games/upstream/policy.html
- Contains ads: yes. In-app purchases: no.

## English (United States) (en-US)

**App name** (max 30)

```
Upstream: Pipe Puzzle
```

**Short description** (max 80)

```
Open hatches, swap pipes and keep the water rising. One leak and it's over!
```

**Full description** (max 4000)

```
“Keep the water flowing!”

The pump is on and the water is already rushing up. Build an endless pipe: open steel hatches, find the right pieces and lay the way higher and higher while the flow keeps speeding up.

One leak and it's all over. But every new run is a chance to climb higher than ever. Take the WATER to new heights!
```

## Russian (ru-RU)

**App name** (max 30)

```
Upstream: трубы-головоломка
```

**Short description** (max 80)

```
Открывайте люки, меняйте трубы и поднимайте воду. Одна утечка — и конец!
```

**Full description** (max 4000)

```
«Не дайте воде остановиться!»

Насос запущен, и вода уже рвётся вверх. Постройте бесконечную трубу: открывайте стальные люки, находите нужные детали и прокладывайте путь всё выше, пока поток набирает скорость.

Одна утечка — и всё кончено. Но каждый новый забег — это шанс подняться выше, чем когда-либо. Ведите ВОДУ к новым рекордам!
```

## Ukrainian (uk)

**App name** (max 30)

```
Upstream: труби-головоломка
```

**Short description** (max 80)

```
Відкривайте люки, міняйте труби й піднімайте воду. Один витік — і кінець!
```

**Full description** (max 4000)

```
«Не дайте воді зупинитися!»

Насос запущено, і вода вже рветься вгору. Збудуйте нескінченну трубу: відкривайте сталеві люки, знаходьте потрібні деталі й прокладайте шлях усе вище, поки потік набирає швидкість.

Один витік — і все скінчено. Але кожен новий забіг — це шанс піднятися вище, ніж будь-коли. Ведіть ВОДУ до нових рекордів!
```

## Spanish (Spain) (es-ES)

**App name** (max 30)

```
Upstream: puzle de tuberías
```

**Short description** (max 80)

```
Abre escotillas, cambia tuberías y haz subir el agua. ¡Una fuga y se acabó!
```

**Full description** (max 4000)

```
«¡Que el agua no se detenga!»

La bomba está en marcha y el agua ya sube con fuerza. Construye una tubería infinita: abre escotillas de acero, encuentra las piezas justas y abre camino cada vez más arriba mientras el caudal gana velocidad.

Una sola fuga y se acabó. Pero cada nueva partida es una oportunidad de llegar más alto que nunca. ¡Lleva el AGUA hasta lo más alto!
```

## Portuguese (Brazil) (pt-BR)

**App name** (max 30)

```
Upstream: puzzle de canos
```

**Short description** (max 80)

```
Abra escotilhas, troque canos e faça a água subir. Um vazamento e acabou!
```

**Full description** (max 4000)

```
“Não deixe a água parar!”

A bomba está ligada e a água já sobe com força. Construa um cano infinito: abra escotilhas de aço, encontre as peças certas e abra caminho cada vez mais alto enquanto o fluxo ganha velocidade.

Um único vazamento e acabou. Mas cada nova partida é uma chance de subir mais alto do que nunca. Leve a ÁGUA a novos recordes!
```

## German (de-DE)

**App name** (max 30)

```
Upstream: Rohr-Puzzle
```

**Short description** (max 80)

```
Luken öffnen, Rohre tauschen und das Wasser steigen lassen. Ein Leck – aus!
```

**Full description** (max 4000)

```
„Halte das Wasser am Fließen!“

Die Pumpe läuft, und das Wasser drängt schon nach oben. Bau ein endloses Rohr: Öffne Stahlluken, finde die richtigen Teile und bahne dir den Weg immer höher, während der Strom immer schneller wird.

Ein einziges Leck, und alles ist vorbei. Doch jede neue Runde ist eine Chance, höher zu kommen als je zuvor. Führe das WASSER zu neuen Rekorden!
```

## French (fr-FR)

**App name** (max 30)

```
Upstream : puzzle de tuyaux
```

**Short description** (max 80)

```
Ouvre les trappes, échange les tuyaux, fais monter l'eau. Une fuite et fini !
```

**Full description** (max 4000)

```
« Ne laisse pas l'eau s'arrêter ! »

La pompe tourne et l'eau monte déjà à toute vitesse. Construis un tuyau infini : ouvre les trappes d'acier, trouve les bonnes pièces et trace la route toujours plus haut pendant que le courant accélère.

Une seule fuite, et tout est fini. Mais chaque nouvelle partie est une chance de monter plus haut que jamais. Mène l'EAU vers de nouveaux records !
```

## Italian (it-IT)

**App name** (max 30)

```
Upstream: puzzle di tubi
```

**Short description** (max 80)

```
Apri i portelli, scambia i tubi e fai salire l'acqua. Una perdita ed è finita!
```

**Full description** (max 4000)

```
«Non lasciare che l'acqua si fermi!»

La pompa è accesa e l'acqua sta già salendo con forza. Costruisci un tubo infinito: apri i portelli d'acciaio, trova i pezzi giusti e apri la strada sempre più in alto mentre il flusso accelera.

Basta una perdita ed è tutto finito. Ma ogni nuova partita è l'occasione per salire più in alto che mai. Porta l'ACQUA verso nuovi record!
```

## Polish (pl-PL)

**App name** (max 30)

```
Upstream: rurowa łamigłówka
```

**Short description** (max 80)

```
Otwieraj włazy, zamieniaj rury i prowadź wodę w górę. Jeden wyciek i koniec!
```

**Full description** (max 4000)

```
„Nie pozwól, by woda stanęła!”

Pompa ruszyła, a woda już pnie się w górę. Zbuduj nieskończoną rurę: otwieraj stalowe włazy, szukaj właściwych elementów i prowadź drogę coraz wyżej, gdy nurt nabiera prędkości.

Jeden wyciek i wszystko skończone. Ale każda nowa gra to szansa, by wspiąć się wyżej niż kiedykolwiek. Poprowadź WODĘ ku nowym rekordom!
```

## Turkish (tr-TR)

**App name** (max 30)

```
Upstream: Boru Bulmacası
```

**Short description** (max 80)

```
Kapakları aç, boruları değiştir, suyu yükselt. Tek bir sızıntı ve oyun biter!
```

**Full description** (max 4000)

```
“Suyun durmasına izin verme!”

Pompa çalıştı ve su şimdiden yukarı fışkırıyor. Sonsuz bir boru inşa et: çelik kapakları aç, doğru parçaları bul ve akış hızlanırken yolu durmadan yukarı taşı.

Tek bir sızıntı ve her şey biter. Ama her yeni oyun, hiç olmadığı kadar yükseğe çıkmak için yeni bir şans. SUYU yeni rekorlara taşı!
```
