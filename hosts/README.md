# 端末ごとの設定

特定の端末にだけ入れる設定を、`hosts/<端末名>/settings.json` に置く。
`uskn-harness install` が、ホスト名（`hostname -s`）と同じ名前の端末の設定を、共通の `tiers/dev/settings.json` に重ねて `~/.claude/settings.json` に置く。
重ね方と、置けない設定は、README の「端末ごとの設定」にある。
