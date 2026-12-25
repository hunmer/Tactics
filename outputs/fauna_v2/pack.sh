set -e
base="../../game-archive/game_data/projects/2d6d852c-42f8-4276-a3b7-5bcd6cf66f4a/content/tiles/animals"
for id in rabbit squirrel fawn; do
 case "$id" in
 rabbit) size=4.1%;;
 squirrel) size=3.8%;;
 fawn) size=7%;;
 esac
 mkdir -p "$base/$id"
 magick "$id/v2/$id.png" -crop 4x2@ +repage -alpha set -fuzz 9% -fill none -draw "color 0,0 floodfill" -trim +repage -flop -filter Box -resize "$size" -channel A -threshold 50% +channel -gravity South -background none -extent 43x43 -roll +0-9 +append -roll -215+0 "$base/$id/walk.png"
 magick "$base/$id/walk.png" -crop 43x43 +repage "$id/v2/frame%d.png"
done
magick "$base/rabbit/walk.png" "$base/squirrel/walk.png" "$base/fawn/walk.png" -append -background "#90ab78" -alpha remove -sample 300% "strips.png"
