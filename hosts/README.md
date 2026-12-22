# 端末ごとの設定

特定の端末にだけ入れる設定を、`hosts/<端末名>/settings.json` に置く。
`uskn-harness install --host <端末名>` が、共通の `tiers/dev/settings.json` に重ねて `~/.claude/settings.json` に置く。
重ね方と、置けない設定は、README の「端末ごとの設定」にある。
