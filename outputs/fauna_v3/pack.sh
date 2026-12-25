set -e
base="../../game-archive/game_data/projects/2d6d852c-42f8-4276-a3b7-5bcd6cf66f4a/content/tiles/animals"
for id in hedgehog raccoon boar duck egret; do
 case "$id" in
 hedgehog) size=4.8%;;
 raccoon) size=5.6%;;
 boar) size=8%;;
 duck) size=4%;;
 egret) size=5.2%;;
 esac
 mkdir -p "$base/$id"
 magick "$id/$id.png" -crop 4x2@ +repage -alpha set -fuzz 8% -fill none -draw "color 0,0 floodfill" -trim +repage -flop -filter Box -resize "$size" -channel A -threshold 50% +channel -gravity South -background none -extent 43x43 -roll +0-9 +append "$base/$id/walk.png"
 magick "$base/$id/walk.png" -crop 43x43 +repage "$id/frame%d.png"
done
magick "$base/hedgehog/walk.png" "$base/raccoon/walk.png" "$base/boar/walk.png" "$base/duck/walk.png" "$base/egret/walk.png" -append -background "#90ab78" -alpha remove -sample 250% "strips.png"
