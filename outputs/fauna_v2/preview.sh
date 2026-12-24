set -e
tmp=$(mktemp -d)
magick -size 180x64 xc:"#839c64" -fill "#91ac72" -draw 'polygon 0,32 60,2 120,32 60,62 polygon 120,32 180,2 180,62' -stroke "#bcd184" -draw 'line 8,45 6,41 line 9,45 10,40 line 12,45 14,43 line 109,24 107,21 line 111,24 112,20 line 173,49 171,45 line 174,49 176,46 line 50,14 48,11 line 51,14 52,10' "$tmp/bg.png"
for i in {0..63}; do
 k=$((i%32)); flip=(); if ((i>=32)); then flip=(-flop); fi
 args=()
 for id in rabbit squirrel fawn; do
 case "$id" in
 rabbit) start=0; dur=11;;
 squirrel) start=60; dur=9;;
 fawn) start=120; dur=20;;
 esac
 t=$((k<6?0:k-6)); ((t>dur)) && t=$dur
 n=$((t*8/dur%8)); dx=$((t*26/dur)); dy=0
 if [[ "$id" == rabbit ]]; then dy=$((t*(dur-t)*24/dur/dur)); fi
 if ((i>=32)); then dx=$((26-dx)); fi
 x=$((start+22-dx)); y=$((6+dx/2-dy))
 args+=( '(' "$id/v2/frame$n.png" "${flip[@]}" ')' -geometry "+$x+$y" -composite )
 done
 magick "$tmp/bg.png" "${args[@]}" -sample 400% "$tmp/f$(printf '%02d' "$i").png"
done
magick -delay 5 -loop 0 "$tmp/"f*.png -layers Optimize "wildlife.gif"
cp "$tmp/f12.png" "/tmp/fauna-preview.png"
