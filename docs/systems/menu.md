# Menus

## Main menu (`godot/menu.tscn`)

The game opens on it: a title and three buttons.

- **Play** starts the game (`start.gd`), flying the design chosen in the
  builder, as `ship_builder.md` says.
- **Ship builder** opens the build screen. Its **Back to the menu** button comes
  back here.
- **Quit** closes the game.

Enter presses the chosen button and the arrows choose: Play is chosen first.

## Pause menu (`godot/pause_menu.gd`)

In the game, Escape pauses everything (`SceneTree.paused`): flight, time warp,
crew, enemies and shells. The menu itself runs while paused.

- **Resume**, or Escape again, carries on. If the mouse was taken for looking
  before, it is taken again.
- **Crew** opens the crew page: who has joined, what each is doing, where
  they came from, and what they think of you and why (`crew.md`). It is
  filled when the menu opens; the game is paused, so it stays true. **Back**,
  or Escape, returns to the first page.
- **People** opens the people page, filled the same way: whom you have talked
  to or heard of, and what you were told of them and by whom,
  and whom you could tell of it
  (`interaction.md`). It scrolls, as it grows with everyone met.
- **Quests** opens the quests page, filled the same way: the promises still to
  keep, with the time left (`interaction.md`), the quests going, with
  what to do next, then those done (`quests.md`).
- **Factions** opens the factions page, filled the same way: the player's
  standing with each faction, and why (`characters.md`).
- **Main menu** leaves the game for the main menu. Nothing is saved.
- **Quit** closes the game.

At a cannon, the first Escape frees the mouse, as before; the next one pauses.

## Changing screens (`godot/screens.gd`)

The new screen takes the old one's place as the current scene, just after the
frame, and the old one is freed with everything in it, so a game left for the
menu is gone. Leaving a paused game unpauses the tree.

The menu preloads the builder and the game. They load the menu only when going
back to it, as preloading each other would go round in a circle.

## Tests

`tests/menu_scene_test.gd` goes from the menu to the builder and back, plays,
pauses, opens the crew and quests pages and steps back from them, resumes with Escape, leaves
for the menu from the pause menu, and plays from the builder.

## Later

- Saving and loading a game.
- Settings: mouse speed, sound, keys.
- A look beyond plain buttons on a dark background.
