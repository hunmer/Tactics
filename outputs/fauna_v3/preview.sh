set -e
tmp=$(mktemp -d)
magick -size 275x70 xc:"#839c64" -fill "#90ac74" -draw 'polygon 0,32 60,2 120,32 60,62 polygon 120,32 180,2 240,32 180,62' -fill "#d6c28a" -draw 'polygon 140,70 275,2 275,70' -fill "#77afaf" -draw 'polygon 165,70 275,15 275,70' -stroke "#b3d8c5" -draw 'line 210,56 220,56 line 218,59 225,59 line 249,51 260,51 line 265,43 271,43' -stroke "#bcd184" -draw 'line 8,45 6,41 line 9,45 10,40 line 12,45 14,43 line 109,24 107,21 line 111,24 112,20 line 173,29 171,25 line 174,29 176,26 line 50,14 48,11 line 51,14 52,10' "$tmp/bg.png"
for i in {0..87}; do
 k=$((i%44)); flip=(); if ((i>=44)); then flip=(-flop); fi
 args=()
 for id in hedgehog raccoon boar duck egret; do
 case "$id" in
 hedgehog) start=0; dur=20;;
 raccoon) start=55; dur=16;;
 boar) start=110; dur=18;;
 duck) start=165; dur=20;;
 egret) start=220; dur=22;;
 esac
 t=$((k<4?0:k-4)); ((t>dur)) && t=$dur
 n=$((t*8/dur%8)); dx=$((t*24/dur))
 if ((k>29)); then n=$(((k-29)*8/6%8)); dx=$((24+(k-29)*22/6)); fi
 if ((k>=35)); then n=0; dx=46; fi
 if ((i>=44)); then dx=$((46-dx)); fi
 x=$((start+29-dx)); y=$((3+dx/2))
 args+=( '(' "$id/frame$n.png" "${flip[@]}" ')' -geometry "+$x+$y" -composite )
 done
 magick "$tmp/bg.png" "${args[@]}" -sample 300% "$tmp/f$(printf '%02d' "$i").png"
done
magick -delay 5 -loop 0 "$tmp/"f*.png -layers Optimize "wildlife.gif"
cp "$tmp/f25.png" "/tmp/fauna3-preview.png"
