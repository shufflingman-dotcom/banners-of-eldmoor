CINDERWAKE • Dark Elf campaign sidebar
Import panel-dark-elf.svg and crest-thorn-crescent.svg as separate textures.
Use the button-* SVGs for standard buttons and end-turn-* for the end turn action.
The three states are normal, hover and pressed. Set them on StyleBoxTexture
resources for Godot's Button theme; put live text in the Button instead of
baking it in. The parchment panel is authored at 300 x 900; button states at
250 x 56; crest at 150 x 150. For the sidebar keep its aspect ratio when
possible, and keep the button labels and realm stats as accessible live text.
The mockup is art only. No UI code, realm figures, or turn logic is included.
