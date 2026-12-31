# personal-mods

My own Brickadia mods. Each folder in `mods/` is a complete mod, the same files the game loads
from `Saved/Mods/<modId>/`. More mods are at <https://mods.brickadia.dev>.

| Icon | Mod | Description | Needs | Share code |
|---|---|---|---|---|
| <img src="mods/chat_command_gate/icon.jpg" width="48" alt=""> | [`chat_command_gate`](mods/chat_command_gate) | A gate that fires on chat messages starting with a prefix, such as `!hello` | base | `e4k-w44-r9z`: View [In-Game](steam://run/2199420//?galleryMod=e4k-w44-r9z) or in the [Gallery](https://brickadia.com/gallery/e4k-w44-r9z) |
| <img src="mods/no_interact_rule/icon.jpg" width="48" alt=""> | [`no_interact_rule`](mods/no_interact_rule) | A game rule that stops players from interacting with bricks | base | `y71-d4p-d4a`: View [In-Game](steam://run/2199420//?galleryMod=y71-d4p-d4a) or in the [Gallery](https://brickadia.com/gallery/y71-d4p-d4a) |
| <img src="mods/invisible_player_gate/icon.jpg" width="48" alt=""> | [`invisible_player_gate`](mods/invisible_player_gate) | Set character visibility with an admin gate or game rule | base, [lib_helpers](https://mods.brickadia.dev/mods/lib_helpers/) | `m36-m9a-27n`: View [In-Game](steam://run/2199420//?galleryMod=m36-m9a-27n) or in the [Gallery](https://brickadia.com/gallery/m36-m9a-27n) |
| <img src="mods/rate_limit_gate/icon.jpg" width="48" alt=""> | [`rate_limit_gate`](mods/rate_limit_gate) | A gate that rate-limits exec signals per key | base | `76p-91h-590`: View [In-Game](steam://run/2199420//?galleryMod=76p-91h-590) or in the [Gallery](https://brickadia.com/gallery/76p-91h-590) |
| <img src="mods/railroad_rampage/icon.jpg" width="48" alt=""> | [`railroad_rampage`](mods/railroad_rampage) | A co-op survival train defense gamemode: place rails as fast as possible, and upgrade your train and gear. Its world is [`worlds/railroad_rampage.brdb`](worlds/railroad_rampage.brdb) | base, [lib_helpers](https://mods.brickadia.dev/mods/lib_helpers/) | `y2z-124-91z`: View [In-Game](steam://run/2199420//?galleryMod=y2z-124-91z) or in the [Gallery](https://brickadia.com/gallery/y2z-124-91z) <br> World `t8s-v10-p85`: View [In-Game](steam://run/2199420//?galleryWorld=t8s-v10-p85) or in the [Gallery](https://brickadia.com/gallery/t8s-v10-p85) |
| <img src="mods/flat_biomes/icon.jpg" width="48" alt=""> | [`flat_biomes`](mods/flat_biomes) | Plate but Wilds: flat terrain like Plate, with studs or tiles, and settings for its height and color | base | `k5n-b8n-77z`: View [In-Game](steam://run/2199420//?galleryMod=k5n-b8n-77z) or in the [Gallery](https://brickadia.com/gallery/k5n-b8n-77z) <br> World `h3w-93b-b8x`: View [In-Game](steam://run/2199420//?galleryWorld=h3w-93b-b8x) or in the [Gallery](https://brickadia.com/gallery/h3w-93b-b8x) |

## Install

Install the mods in-game, then add them to your world. To find one in the mod gallery, search
for its share code from the table above. To run one from this repo instead, copy
its folder into the game's Mods folder:

- client: `%LOCALAPPDATA%\Brickadia\Saved\Mods\<modId>\`;
- server: `<server>/data/Saved/Mods/<modId>/`.

## License

Everything here (code and images) is under the [MIT License](LICENSE).
