# Fonts of the HMI

## FraktalSymbols.otf

The Web HMI must not fetch anything from the internet. Its text font, Roboto, comes with the
Flutter build (`--no-web-resources-cdn`) and lacks a few characters that the HMI itself shows.
This font holds only those: `↑ → ↓ ∥` and the language names `中文`, `日本語` and `한국어`.

It is a subset of Noto Sans CJK SC Regular 2.004, renamed, under the SIL Open Font License 1.1
([OFL.txt](OFL.txt)). When an HMI text needs another character outside Roboto, make the subset
again with fontTools and add the character to the list above.

## RobotoMono-Regular.ttf and RobotoMono-Bold.ttf

The Web HMI's fixed-width font, for codes, signal names and the themes that use one. Without it a
browser shows these texts in Roboto, where the characters have different widths. Panels with their
own fonts do not use it.

Roboto Mono 2.000985, unchanged, as Flutter 3.47.5 ships it with Dart DevTools, under the Apache
License 2.0 ([RobotoMono-LICENSE.txt](RobotoMono-LICENSE.txt)).
