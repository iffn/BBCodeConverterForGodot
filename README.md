# BBCodeConverterForGodot
A custom WYSIWYG (What You See Is What You Get) rich-text editor for Godot, enabling direct visual formatting and precise mouse selection without exposing underlying markup to the user.

This is done by using SubViewports with special versions of the text with for character identification through color and highlight/caret positioning.

This was created with `Godot_v4.7`

## How to use:
- Add the folder to you Godot resource folder.
- Open and run `BBCodeConverter.tscn`
- Use Ctrl/Cmd+A to select all text.
- Use Ctrl/Cmd+Left or Right to move by word, Home/End to move to the line boundaries, and hold Shift to extend the selection.
- Use Ctrl/Cmd+C to copy selected BBCode, Ctrl/Cmd+V to paste with BBCode, and Ctrl/Cmd+Shift+V to paste as plain text.
- Use Ctrl/Cmd+Z to undo and Ctrl/Cmd+Y or Ctrl/Cmd+Shift+Z to redo editor changes. The editor keeps up to 100 document-changing actions.

## BBCode editing tests
Open `tests/BBCodeEditingTests.tscn` in the Godot editor and press F6 to run it.
The runner reports separate BBCode utility, TextBuffer, and editor integration suites. TODOs are grouped with their suite and excluded from the pass count. Select the multiline report and use Ctrl+A, Ctrl+C to copy it. Use **Run intentional failure demo** to check failure reporting.

## Architecture Diagram

```mermaid
flowchart LR
	%% Inputs and Controller
	User -->|Keystrokes & Clicks| RTE[RichTextEditor]
	
	%% Model
	RTE -->|Edits Text| TB[TextBuffer & ColorIDMapper]
	
	%% Views & Viewports Pipeline
	TB -->|Raw BBCode| VLabel[VisibleText Label]
	
	subgraph Viewports [The Dual Sub-Viewport Engine]
		HTV[HitTest Viewport<br><i>Decodes mouse clicks via RGB Color IDs</i>] 
		CSO[Selection Overlay<br><i>Draws cursors & highlights via shader</i>]
		
		HTV -->|Character Index| CSO
	end

	RTE -->|Coordinates| Viewports
	CSO -->|Shader Mask Texture| VLabel
