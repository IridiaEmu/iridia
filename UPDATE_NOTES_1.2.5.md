# Drafts for 1.2.5: update notes

Nothing here has been sent anywhere. The 1.2 drafts stay in UPDATE_NOTES_1.2.md.

## What's New

Paste each block into App Store Connect for that locale. Every item was checked against the code or a measurement:
- Opens faster: phone launch to first frame 521 ms (build 22) to 327 ms (Instruments App Launch, iPhone 16 Pro).
- Wii U loads faster: BotW reached gameplay in ~81 s instead of ~90 s on the iPad Pro (A12X); the background shader cache saved 1.09 s on the Mac in 4 of 4 rounds.
- Wii U on 4 GB devices: WiiUModel.memoryTier (1.2 required 8 GB); the 4 GB note shows once (cafeLowMemoryNoteShown).
- ASTC: on by default where the GPU has no BC support (LatteToMtl.cpp); 1 byte per texel instead of 16.
- GPU fault fix: iPad Pro A12X, Use less memory, 0 faults after the fix; shipped 1.2 faulted at world load.

### English (en-US)

```
• Now in Spanish, French, German, Italian, Portuguese (Brazil), Chinese (Simplified and Traditional) and Korean, alongside English and Japanese
• Opens faster, and no longer asks for local network access
• Improved trigger support for GameCube games, including half presses on controllers and touch controls
• Keyboards work as GameCube controllers without any setup
• Edit Layout for GameCube touch controls now changes the controls you see in games
• New portrait controller backgrounds for Wii and Wii U, with a color setting
• Wii U in landscape: the small screen window can now be placed anywhere
• Free play is now 15 minutes every 24 hours on each console, so you can see how Iridia runs on your device. One purchase unlocks unlimited play on every console, now and later
• Wii U now runs on iPhones and iPads with 4 GB of memory or more. On 4 GB devices, a one-time note explains that large games may not run
• Wii U textures are stored as ASTC on devices without BC texture support, so they use less memory
• Wii U games load faster
• Fixed Wii U games freezing and then closing on some iPads when Use less memory is on
• Wii U disc key fixes
• Other fixes
```

### Japanese (ja)

```
• スペイン語、フランス語、ドイツ語、イタリア語、ポルトガル語（ブラジル）、中国語（簡体字・繁体字）、韓国語に対応しました（英語と日本語に加えて）
• 起動が速くなり、ローカルネットワークへのアクセスを求めなくなりました
• GameCubeのゲームでトリガーの対応が向上しました。コントローラーとタッチ操作の両方で半押しができます
• キーボードが設定なしでGameCubeのコントローラーとして使えます
• GameCubeのタッチ操作で「レイアウトを編集」の変更がゲーム中に反映されるようになりました
• WiiとWii Uの縦持ちのコントローラーに新しい背景を追加し、色を設定で選べるようになりました
• Wii Uの横持ちで、小さな画面のウインドウを好きな場所に置けるようになりました
• 無料プレイは各ゲーム機で 24 時間ごとに 15 分になりました。お使いのデバイスで Iridia がどのように動くかを確かめられます。1 回の購入で、今後追加されるものも含めすべてのゲーム機を無制限に遊べます
• Wii Uが4 GB以上のメモリーを搭載したiPhoneとiPadで動くようになりました。4 GBの機種では、大きなゲームは動かない場合があることを最初に一度だけお知らせします
• BCテクスチャに対応していない機種では、Wii UのテクスチャをASTCで保存し、メモリーの使用量を減らします
• Wii Uのゲームの読み込みが速くなりました
• 一部のiPadで「メモリーを節約」がオンのとき、Wii Uのゲームが止まってから終了する問題を修正しました
• Wii Uのディスクキーに関する修正
• その他の修正
```

### Spanish (es-MX and es-ES)

```
• Ahora en español, francés, alemán, italiano, portugués (Brasil), chino (simplificado y tradicional) y coreano, además de inglés y japonés
• Abre más rápido y ya no pide acceso a la red local
• Mejor compatibilidad con los gatillos en juegos de GameCube, con pulsación a medias en mandos y en los controles táctiles
• Los teclados funcionan como mandos de GameCube sin configurar nada
• Editar diseño en los controles táctiles de GameCube ahora cambia los controles que ves en los juegos
• Nuevos fondos para los controles en vertical de Wii y Wii U, con un ajuste de color
• Wii U en horizontal: la ventana pequeña de la pantalla ahora se puede colocar en cualquier lugar
• El juego gratis ahora es de 15 minutos cada 24 horas en cada consola, para que veas cómo funciona Iridia en tu dispositivo. Una sola compra desbloquea el juego ilimitado en todas las consolas, ahora y en el futuro
• Wii U ahora funciona en iPhone y iPad con 4 GB de memoria o más. En los dispositivos de 4 GB, un aviso que se muestra una sola vez explica que los juegos grandes pueden no funcionar
• Las texturas de Wii U se guardan en ASTC en los dispositivos sin compatibilidad con texturas BC, así que usan menos memoria
• Los juegos de Wii U cargan más rápido
• Se corrigió que los juegos de Wii U se congelaran y luego se cerraran en algunos iPad con Usar menos memoria activado
• Correcciones en las claves de disco de Wii U
• Otras correcciones
```

### French (fr-FR and fr-CA)

```
• Désormais en espagnol, français, allemand, italien, portugais (Brésil), chinois (simplifié et traditionnel) et coréen, en plus de l'anglais et du japonais
• S'ouvre plus vite et ne demande plus l'accès au réseau local
• Meilleure prise en charge des gâchettes dans les jeux GameCube, avec les demi-pressions sur les manettes et les commandes tactiles
• Les claviers fonctionnent comme des manettes GameCube sans aucun réglage
• Modifier la disposition des commandes tactiles GameCube change désormais les commandes affichées en jeu
• Nouveaux fonds pour les commandes en mode portrait sur Wii et Wii U, avec un réglage de couleur
• Wii U en mode paysage : la petite fenêtre d'écran peut maintenant être placée n'importe où
• Le jeu gratuit est désormais de 15 minutes toutes les 24 heures sur chaque console, pour voir comment Iridia tourne sur votre appareil. Un seul achat débloque le jeu illimité sur toutes les consoles, actuelles et futures
• La Wii U fonctionne désormais sur les iPhone et iPad dotés de 4 Go de mémoire ou plus. Sur les appareils de 4 Go, un message affiché une seule fois indique que les grands jeux peuvent ne pas fonctionner
• Les textures Wii U sont stockées en ASTC sur les appareils sans prise en charge des textures BC, elles utilisent donc moins de mémoire
• Les jeux Wii U se chargent plus vite
• Correction des jeux Wii U qui se figeaient puis se fermaient sur certains iPad quand Utiliser moins de mémoire est activé
• Corrections des clés de disque Wii U
• Autres corrections
```

### German (de-DE)

```
• Jetzt auf Spanisch, Französisch, Deutsch, Italienisch, Portugiesisch (Brasilien), Chinesisch (vereinfacht und traditionell) und Koreanisch, neben Englisch und Japanisch
• Startet schneller und fragt nicht mehr nach Zugriff auf das lokale Netzwerk
• Bessere Unterstützung der Schultertasten in GameCube-Spielen, mit halbem Drücken auf Controllern und den Touch-Steuerelementen
• Tastaturen funktionieren ohne Einrichtung als GameCube-Controller
• Layout bearbeiten für die GameCube-Touch-Steuerelemente ändert jetzt die Steuerelemente, die Sie im Spiel sehen
• Neue Hintergründe für die Steuerung im Hochformat bei Wii und Wii U, mit einer Farbeinstellung
• Wii U im Querformat: Das kleine Bildschirmfenster lässt sich jetzt an jede beliebige Stelle schieben
• Gratis spielen jetzt 15 Minuten alle 24 Stunden pro Konsole, damit Sie sehen können, wie Iridia auf Ihrem Gerät läuft. Ein Kauf schaltet unbegrenztes Spielen auf jeder Konsole frei, heute und künftig
• Wii U läuft jetzt auf iPhones und iPads mit 4 GB Arbeitsspeicher oder mehr. Auf Geräten mit 4 GB erklärt ein einmaliger Hinweis, dass große Spiele eventuell nicht laufen
• Wii-U-Texturen werden auf Geräten ohne Unterstützung für BC-Texturen als ASTC gespeichert und brauchen so weniger Speicher
• Wii-U-Spiele laden schneller
• Behoben: Wii-U-Spiele froren auf manchen iPads ein und wurden dann beendet, wenn Weniger Speicher nutzen aktiviert ist
• Korrekturen bei Wii-U-Disc-Schlüsseln
• Weitere Korrekturen
```

### Italian (it)

```
• Ora in spagnolo, francese, tedesco, italiano, portoghese (Brasile), cinese (semplificato e tradizionale) e coreano, oltre a inglese e giapponese
• Si apre più velocemente e non chiede più l'accesso alla rete locale
• Migliore supporto dei grilletti nei giochi GameCube, con la pressione a metà sui controller e sui controlli touch
• Le tastiere funzionano come controller GameCube senza alcuna configurazione
• Modifica layout per i controlli touch GameCube ora cambia i controlli che vedi nei giochi
• Nuovi sfondi per i comandi in verticale di Wii e Wii U, con un'impostazione del colore
• Wii U in orizzontale: la piccola finestra dello schermo ora si può mettere in qualsiasi punto
• Il gioco gratuito ora è di 15 minuti ogni 24 ore su ogni console, così puoi vedere come gira Iridia sul tuo dispositivo. Un solo acquisto sblocca il gioco illimitato su ogni console, ora e in futuro
• Wii U ora funziona su iPhone e iPad con 4 GB di memoria o più. Sui dispositivi da 4 GB, un avviso mostrato una sola volta spiega che i giochi grandi potrebbero non funzionare
• Le texture Wii U vengono salvate in ASTC sui dispositivi senza supporto per le texture BC, così usano meno memoria
• I giochi Wii U si caricano più velocemente
• Risolto un problema per cui su alcuni iPad i giochi Wii U si bloccavano e poi si chiudevano con Usa meno memoria attivo
• Correzioni per le chiavi disco Wii U
• Altre correzioni
```

### Portuguese, Brazil (pt-BR)

```
• Agora em espanhol, francês, alemão, italiano, português (Brasil), chinês (simplificado e tradicional) e coreano, além de inglês e japonês
• Abre mais rápido e não pede mais acesso à rede local
• Melhor suporte aos gatilhos em jogos de GameCube, com meio aperto nos controles físicos e nos controles de toque
• Teclados funcionam como controles de GameCube sem nenhuma configuração
• Editar layout nos controles de toque de GameCube agora muda os controles que você vê nos jogos
• Novos fundos para os controles na vertical do Wii e do Wii U, com um ajuste de cor
• Wii U na horizontal: a janela pequena da tela agora pode ficar em qualquer lugar
• O jogo grátis agora é de 15 minutos a cada 24 horas em cada console, para você ver como o Iridia roda no seu aparelho. Uma única compra libera jogo ilimitado em todos os consoles, agora e no futuro
• O Wii U agora funciona em iPhones e iPads com 4 GB de memória ou mais. Nos aparelhos com 4 GB, um aviso mostrado uma única vez explica que jogos grandes podem não funcionar
• As texturas do Wii U são guardadas em ASTC nos aparelhos sem suporte a texturas BC, então usam menos memória
• Os jogos de Wii U carregam mais rápido
• Corrigido: jogos de Wii U travavam e depois fechavam em alguns iPads com Usar menos memória ativado
• Correções nas chaves de disco do Wii U
• Outras correções
```

### Chinese, Simplified (zh-Hans)

```
• 新增西班牙语、法语、德语、意大利语、葡萄牙语（巴西）、中文（简体和繁体）和韩语，另有英语和日语
• 打开更快，并且不再请求本地网络权限
• 改进 GameCube 游戏的扳机键支持，手柄和触控按键都可以半按
• 键盘无需设置即可用作 GameCube 手柄
• GameCube 触控按键的“编辑布局”现在会改变游戏中显示的按键
• Wii 和 Wii U 的竖屏触控按键新增背景，并可在设置中选择颜色
• Wii U 横屏时，小画面窗口现在可以放在任意位置
• 免费游玩改为每台主机每 24 小时 15 分钟，让你看看 Iridia 在你的设备上运行得怎么样。一次购买即可在现在和今后的所有主机上无限畅玩
• Wii U 现在可以在内存 4 GB 或以上的 iPhone 和 iPad 上运行。在 4 GB 设备上，会显示一次提示，说明大型游戏可能无法运行
• 在不支持 BC 纹理的设备上，Wii U 纹理以 ASTC 格式存储，占用内存更少
• Wii U 游戏载入更快
• 修复了部分 iPad 在打开“减少内存占用”时 Wii U 游戏卡住然后关闭的问题
• Wii U 光盘密钥相关修复
• 其他修复
```

### Chinese, Traditional (zh-Hant)

```
• 新增西班牙文、法文、德文、義大利文、葡萄牙文（巴西）、中文（簡體與繁體）和韓文，另有英文和日文
• 開啟更快，且不再要求區域網路權限
• 改善 GameCube 遊戲的扳機鍵支援，控制器和觸控按鍵都可以半按
• 鍵盤不需設定即可當作 GameCube 控制器使用
• GameCube 觸控按鍵的「編輯配置」現在會改變遊戲中顯示的按鍵
• Wii 和 Wii U 的直向觸控按鍵新增背景，並可在設定中選擇顏色
• Wii U 橫向時，小畫面視窗現在可以放在任何位置
• 免費遊玩改為每台主機每 24 小時 15 分鐘，讓你看看 Iridia 在你的裝置上執行得怎麼樣。購買一次即可在現在與日後的所有主機上無限暢玩
• Wii U 現在可在記憶體 4 GB 以上的 iPhone 和 iPad 上執行。在 4 GB 裝置上，會顯示一次提示，說明大型遊戲可能無法執行
• 在不支援 BC 材質的裝置上，Wii U 材質以 ASTC 格式儲存，佔用記憶體更少
• Wii U 遊戲載入更快
• 修正部分 iPad 在開啟「減少記憶體用量」時 Wii U 遊戲卡住後關閉的問題
• Wii U 光碟金鑰相關修正
• 其他修正
```

### Korean (ko)

```
• 스페인어, 프랑스어, 독일어, 이탈리아어, 포르투갈어(브라질), 중국어(간체 및 번체), 한국어를 지원합니다(영어, 일본어와 함께)
• 더 빨리 열리고, 더 이상 로컬 네트워크 접근을 요청하지 않습니다
• GameCube 게임의 트리거 지원이 개선되어 컨트롤러와 터치 컨트롤 모두 반쯤 누르기가 됩니다
• 키보드를 별도 설정 없이 GameCube 컨트롤러로 쓸 수 있습니다
• GameCube 터치 컨트롤의 레이아웃 편집이 이제 게임 중 보이는 컨트롤에 적용됩니다
• Wii와 Wii U의 세로 모드 컨트롤러에 새 배경 추가, 색상 설정 지원
• Wii U 가로 화면에서 작은 화면 창을 원하는 곳에 둘 수 있습니다
• 무료 플레이가 기종마다 24시간마다 15분으로 바뀌었습니다. 내 기기에서 Iridia가 어떻게 실행되는지 확인할 수 있으며, 한 번 구입하면 지금과 앞으로의 모든 기종을 무제한으로 플레이할 수 있습니다
• Wii U가 이제 메모리 4GB 이상의 iPhone과 iPad에서 실행됩니다. 4GB 기기에서는 큰 게임이 실행되지 않을 수 있다는 안내가 한 번 표시됩니다
• BC 텍스처를 지원하지 않는 기기에서는 Wii U 텍스처를 ASTC로 저장해 메모리를 덜 씁니다
• Wii U 게임 로딩이 빨라졌습니다
• 일부 iPad에서 메모리 적게 사용이 켜져 있을 때 Wii U 게임이 멈춘 뒤 종료되던 문제를 수정했습니다
• Wii U 디스크 키 관련 수정
• 기타 수정
```

## New languages

App text, the photo permission prompt and the in-app help are translated into:

| Language | Folder | App Store locale |
|---|---|---|
| Spanish (Latin America and Spain, one shared translation) | es.lproj | es-MX, es-ES |
| French | fr.lproj | fr-FR (also fr-CA) |
| German | de.lproj | de-DE |
| Italian | it.lproj | it |
| Portuguese (Brazil) | pt-BR.lproj | pt-BR |
| Chinese, Simplified | zh-Hans.lproj | zh-Hans |
| Chinese, Traditional | zh-Hant.lproj | zh-Hant |
| Korean | ko.lproj | ko |

Store listings for each are in Store/LISTING_1.2.5_<language>.md.

## Live listing lines to update (en-US and ja)

The live 1.2 listings still say Wii is new and Wii U needs 8 GB. Replace these when submitting 1.2.5 (nothing has been changed in App Store Connect).

en-US
- Promotional text: `Play your own GameCube, Wii and Wii U games on one shelf. Now in 10 languages, with Wii U on more iPhones and iPads.`
- Description: `WII (NEW)` becomes `WII`.
- Description, Wii U: `• Plays WUA files, title folders and homebrew (RPX)` becomes `• Plays WUA and WUX files, title folders and homebrew (RPX)`.
- Description: the free play heading `FREE TO TRY` becomes `FREE PLAY`, and its paragraph becomes `Each console gets 15 free minutes every 24 hours, so you can see how Iridia runs on your device. Time in the pause menu doesn't count. One purchase unlocks unlimited play with no limits on all three, and on any consoles added in the future. No subscription, no ads.`
- Description, Wii U: the "Needs 8 GB" line becomes `• Needs at least 4 GB of memory and runs best with 8 GB (iPhone 15 Pro or later, iPad with M1 or later, or iPad mini with A17 Pro). On 4 GB devices, large games may not run. Games may run slowly or show glitches.`

ja
- Promotional text: `手持ちの GameCube、Wii、Wii U のゲームを 1 つの棚で遊べます。10 言語に対応し、Wii U はより多くの iPhone と iPad で動くようになりました。`
- Description: `WII（新機能）` becomes `WII`.
- Description: the free play heading `無料でお試し` becomes `無料プレイ`, and its paragraph becomes `各ゲーム機で 24 時間ごとに 15 分間無料で遊べるので、お使いのデバイスで Iridia がどのように動くかを確かめられます。ポーズメニューの時間は数えません。1 回の購入で 3 機種すべてが制限なく遊べ、今後追加される機種も含まれます。サブスクリプションも広告もありません。`
- Description, Wii U: the WUA line adds WUX (`WUA と WUX ファイル`), and the 8 GB line becomes `• 4 GB 以上のメモリーが必要で、8 GB で最もよく動きます（iPhone 15 Pro 以降、M1 以降の iPad、A17 Pro 搭載の iPad mini）。4 GB の機種では、大きなゲームは動かない場合があります。ゲームの動作が遅くなったり、表示が乱れたりすることがあります。`
