# 도돌이 이미지 제작 기록

## 앱 아이콘

내장 이미지 생성 도구로 새 [투명 PNG 원본](../Artwork/Dodori.png)을 만들었다. [변환 스크립트](../Scripts/icon.sh)는 이 원본의 알파 채널을 유지하면서 16~1024픽셀의 일반·Retina용 이미지 10개를 만들고 macOS의 iconutil로 [Dodori.icns](../Dodori/Resources/Dodori.icns)에 묶는다. [밝은 배경과 어두운 배경에서 크기별로 비교한 화면](icons.png)에서 형태를 확인할 수 있다.

아래는 이미지 생성에 사용한 전체 프롬프트다.

```text
Use case: logo-brand
Asset type: one production-ready square macOS music player app icon for Dodori, named after the music notation repeat sign. A brand-new signature icon.
Primary request: A premium tactile dark violet rounded-square tile with one bold, luminous lilac END REPEAT musical symbol in the middle, over a subtle ink-violet iridescent vinyl record embedded into the tile. The symbol is the hero.
Subject: The end repeat symbol has exactly FOUR simple shapes. From left to right: two distinct round dots stacked vertically like a colon on the left, then one slim vertical bar, then one wider vertical bar on the far right. Colon plus double bar. Both upright bars have the exact same height and have softly rounded ends. Dot diameters about the width of the thick bar, generous dark gaps between all 4 pieces. No other mark. Center the four shapes together. Dots and bars are solid pearly lavender, almost white at top, glowing periwinkle at bottom. Soft chamfer with crisp highlights, subtly raised.
Style: exceptionally clean, beautifully lit industrial design, clear at tiny icon sizes. A soft polished charcoal amethyst rounded-square app tile with continuous corners and a narrow violet edge bevel. Subdued delicately reflective concentric grooves and deep violet light flares on the dark inset record behind the glyph. Restrained and graphic. The four solid shapes dramatically contrast with the dark disc.
Composition: Straight-on orthographic. Perfectly square image 1024 by 1024. One complete centered Mac rounded-square icon tile with equal TRANSPARENT margin on all four sides, tile occupies about 82% of the canvas width. Central mark occupies 62% of the tile height. Entire silhouette is visible, no cropping. Genuine alpha outside the tile.
Avoid: letters, words, labels, staff lines, note glyphs, arrows, pause triangles, extra dots, extra bars, asymmetric perspective, wires, knobs, gradients outside icon, background behind tile, mockup, frames, watermark.
```

## 커버 아트

내장 이미지 생성 도구(image_gen)로 생성한 [Moon.png](../Dodori/Resources/Moon.png)를 사용한다. 아래는 원본 프롬프트다.

```text
Use case: stylized-concept
Asset type: square cover art for a music player, used on the front of a vinyl sleeve.
An evocative, sophisticated ambient electronica album cover. Surreal monochrome violet landscape of sweeping large folded velvety dunes, flowing like waves of sound into the distance. A single huge luminous pale lavender full moon behind the crest at upper center, with a subtle halo in a dusky deep amethyst sky and just a few very fine pinprick stars. The foreground has strong graphic curved dark ink purple silhouettes, their undulating crests outlined in vivid lilac with a hint of rose light. Bold serene composition, dreamlike depth, tactile fine film grain, premium analog print texture, elegant, minimalist, atmospheric. Designed to also read beautifully at thumbnail size.
Square 1:1 artwork, edge to edge. Only the landscape itself. No typography, no text, no letters, no logos or glyphs. No people, no buildings, no trees, no frame, no margins, no mockup, no vinyl record or physical sleeve.
```
