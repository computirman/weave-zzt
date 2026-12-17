{
	Copyright (c) 2020 Adrian Siekierka

	Based on a reconstruction of code from ZZT,
	Copyright 1991 Epic MegaGames, used with permission.

	Permission is hereby granted, free of charge, to any person obtaining a copy
	of this software and associated documentation files (the "Software"), to deal
	in the Software without restriction, including without limitation the rights
	to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
	copies of the Software, and to permit persons to whom the Software is
	furnished to do so, subject to the following conditions:

	The above copyright notice and this permission notice shall be included in all
	copies or substantial portions of the Software.

	THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
	IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
	FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
	AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
	LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
	OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
	SOFTWARE.
}

{$IFDEF FPC}
{$PACKRECORDS 1}
{$ENDIF}

{$I-}
{$V-}
unit TxtWind;

interface
	uses Gamevars,ZVideo;
	const
{$IFDEF SDL2}
		MAX_TEXT_WINDOW_LINES = 6144;
{$ELSE}
		MAX_TEXT_WINDOW_LINES = 1024;
{$ENDIF}
		TextWindowX = 5;
		TextWindowY = 3;
		TextWindowWidth = 50;
		TextWindowHeight = 18;
		MAX_LINE_LENGTH = 50;
		TWS_HYPERLINK_AS_SELECT = $01;
		TWS_VIEWING_FILE = $02;
		TWS_IGNORE_HYPERLINKS = $04;
	type
{$IFDEF SDL2}
		TExtensionString = string[12];
{$ELSE}
		TExtensionString = string[4];
{$ENDIF}
		TTextWindowLine = string[MAX_LINE_LENGTH];
		PTTextWindowLine = ^TTextWindowLine;
		TTextWindowState = record
			Selectable: boolean;
			LineCount: integer;
			LinePos: integer;
			Lines: array[1 .. MAX_TEXT_WINDOW_LINES] of PTTextWindowLine;
			Hyperlink: string[20];
			Title: TTextWindowLine;
			ScreenCopy: array[1 .. 25] of TScreenCopyLine;
		end;
	var
		TextWindowStrInnerEmpty: TVideoLine;
		TextWindowStrText: TVideoLine;
		TextWindowStrInnerLine: TVideoLine;
		TextWindowStrTop: TVideoLine;
		TextWindowStrBottom: TVideoLine;
		TextWindowStrSep: TVideoLine;
		TextWindowStrInnerSep: TVideoLine;
		TextWindowStrInnerArrows: TVideoLine;
		TextWindowRejected: boolean;
	procedure TextWindowInitState(var state: TTextWindowState);
	procedure TextWindowDrawOpen(var state: TTextWindowState);
	procedure TextWindowDrawClose(var state: TTextWindowState);
	procedure TextWindowDraw(var state: TTextWindowState; withoutFormatting, viewingFile: boolean);
	procedure TextWindowAppend(var state: TTextWindowState; line: TTextWindowLine);
	procedure TextWindowFree(var state: TTextWindowState);
	procedure TextWindowSelect(var state: TTextWindowState; flags: byte);
	procedure TextWindowSort(var state: TTextWindowState; fromIdx, toIdx: integer);
	procedure TextWindowOpenFile(filename: TFilenameString; var state: TTextWindowState; editing, showError: boolean);
	procedure TextWindowDisplayFile(filename: TFilenameString; title: TTextWindowLine);
	procedure TextWindowInit;
	procedure GameAboutScreen;

implementation
uses Crt, Sounds, TimerSys, ZInput, Keys, FileSel, FileSys, Game;

procedure GameAboutScreen;
	var
		textWindow: TTextWindowState;
		i: integer;
	begin
		TextWindowInitState(textWindow);
		textWindow.Selectable := false;
		textWindow.Title := 'License Info';
		TextWindowAppend(textWindow,'The Reconstruction of ZZT');
		TextWindowAppend(textWindow,'');
		TextWindowAppend(textWindow,'Copyright (c) 2020 Adrian Siekierka');
		TextWindowAppend(textWindow,'Based on a reconstruction of code');
		TextWindowAppend(textWindow,'from ZZT, Copyright 1991 Epic MegaGames,');
		TextWindowAppend(textWindow,'used with permission.');
		TextWindowAppend(textWindow,'');
		TextWindowAppend(textWindow,'Permission is hereby granted, free of');
		TextWindowAppend(textWindow,'charge, to any person obtaining a copy');
		TextWindowAppend(textWindow,'of this software and associated');
		TextWindowAppend(textWindow,'documentation files (the "Software"), to');
		TextWindowAppend(textWindow,'deal in the Software without restriction,');
		TextWindowAppend(textWindow,'including without limitation the rights');
		TextWindowAppend(textWindow,'to use, copy, modify, merge, publish,');
		TextWindowAppend(textWindow,'distribute, sublicense, and/or sell');
		TextWindowAppend(textWindow,'copies of the Software, and to permit');
		TextWindowAppend(textWindow,'persons to whom the Software is');
		TextWindowAppend(textWindow,'furnished to do so, subject to the');
		TextWindowAppend(textWindow,'following conditions:');
		TextWindowAppend(textWindow,'');
		TextWindowAppend(textWindow,'The above copyright notice and this');
		TextWindowAppend(textWindow,'permission notice shall be included in');
		TextWindowAppend(textWindow,'all copies or substantial portions of');
		TextWindowAppend(textWindow,'the Software.');
		TextWindowAppend(textWindow,'');
		TextWindowAppend(textWindow,'THE SOFTWARE IS PROVIDED "AS IS",');
		TextWindowAppend(textWindow,'WITHOUT WARRANTY OF ANY KIND, EXPRESS');
		TextWindowAppend(textWindow,'OR IMPLIED, INCLUDING BUT NOT LIMITED');
		TextWindowAppend(textWindow,'TO THE WARRANTIES OF MERCHANTABILITY,');
		TextWindowAppend(textWindow,'FITNESS FOR A PARTICULAR PURPOSE AND');
		TextWindowAppend(textWindow,'NONINFRINGEMENT. IN NO EVENT SHALL THE');
		TextWindowAppend(textWindow,'AUTHORS OR COPYRIGHT HOLDERS BE LIABLE');
		TextWindowAppend(textWindow,'FOR ANY CLAIM, DAMAGES OR OTHER');
		TextWindowAppend(textWindow,'LIABILITY, WHETHER IN AN ACTION OF');
		TextWindowAppend(textWindow,'CONTRACT, TORT OR OTHERWISE, ARISING');
		TextWindowAppend(textWindow,'FROM, OUT OF OR IN CONNECTION WITH THE');
		TextWindowAppend(textWindow,'SOFTWARE OR THE USE OR OTHER DEALINGS IN');
		TextWindowAppend(textWindow,'THE SOFTWARE.');
		TextWindowDrawOpen(textWindow);
		TextWindowSelect(textWindow, TWS_IGNORE_HYPERLINKS);
		TextWindowDrawClose(textWindow);
		TextWindowFree(textWindow);
	end;

procedure TextWindowInitState(var state: TTextWindowState);
	begin
		with state do begin
			LineCount := 0;
			LinePos := 1;
		end;
	end;

procedure TextWindowDrawTitle(color: integer; title: TTextWindowLine);
	begin
		VideoWriteText(XDat.Params[27] + 2, XDat.Params[28] + 1, color, TextWindowStrInnerEmpty);
		VideoWriteText(XDat.Params[27] + ((XDat.Params[29] - Length(title)) div 2), XDat.Params[28] + 1, color, title);
	end;

function AsColor(fg, bg: integer): byte;
	begin
		AsColor := ((bg * 16) + fg) + $00;
	end;

procedure TextWindowDrawOpen(var state: TTextWindowState);
	var
		ix, iy: integer;
	begin
		if XDat.Params[31] <= 0 then begin
			with state do begin
				for iy := 1 to (XDat.Params[30] + 1) do
					VideoMove(XDat.Params[27], iy + XDat.Params[28] - 1, XDat.Params[29], @ScreenCopy[iy], false);

				for iy := (XDat.Params[30] div 2) downto 0 do begin
					VideoWriteText(XDat.Params[27], XDat.Params[28] + iy + 1,
						AsColor(XDat.Params[THEME_START + 1],0), TextWindowStrText);
					VideoWriteText(XDat.Params[27], XDat.Params[28] + XDat.Params[30] - iy - 1,
						AsColor(XDat.Params[THEME_START + 1],0), TextWindowStrText);
					VideoWriteText(XDat.Params[27], XDat.Params[28] + iy,
						AsColor(XDat.Params[THEME_START + 1],0), TextWindowStrTop);
					VideoWriteText(XDat.Params[27], XDat.Params[28] + XDat.Params[30] - iy,
						AsColor(XDat.Params[THEME_START + 1],0), TextWindowStrBottom);
					Delay(9);
				end;

				TextWindowDrawTitle(AsColor(XDat.Params[THEME_START + 2],
					XDat.Params[THEME_START]), Title);
				VideoWriteText(XDat.Params[27], XDat.Params[28] + 2, AsColor(XDat.Params[THEME_START + 1],0), TextWindowStrSep);
			end;
		end else begin
			state.LinePos := (XDat.Params[30] div 2) + 1;
			VideoWriteText(XDat.Params[27] - 1, XDat.Params[28] - 1,
				AsColor(XDat.Params[THEME_START + 1],0), TextWindowStrTop);
			VideoWriteText(XDat.Params[27] - 1, XDat.Params[28] + XDat.Params[30],
				AsColor(XDat.Params[THEME_START + 1],0), TextWindowStrBottom);
		end;
	end;

procedure TextWindowDrawClose(var state: TTextWindowState);
	var
		ix, iy: integer;
	begin
		if XDat.Params[31] <= 0 then begin
			with state do begin
				for iy := 0 to (XDat.Params[30] div 2) do begin
					VideoWriteText(XDat.Params[27], XDat.Params[28] + iy,
						AsColor(XDat.Params[THEME_START + 1],0), TextWindowStrTop);
					VideoWriteText(XDat.Params[27], XDat.Params[28] + XDat.Params[30] - iy,
						AsColor(XDat.Params[THEME_START + 1],0), TextWindowStrBottom);
					Delay(8);
					VideoMove(XDat.Params[27], XDat.Params[28] + iy, XDat.Params[29],
						@ScreenCopy[iy + 1], true);
					VideoMove(XDat.Params[27], XDat.Params[28] + XDat.Params[30] - iy, XDat.Params[29],
						@ScreenCopy[(XDat.Params[30] - iy) + 1], true);
				end;
			end;
		end else begin
			scheduledUpdates.UpdateTheme := true;
			scheduledUpdates.UpdateSidebar := true;
			scheduledUpdates.UpdateBoard := true;
		end;
	end;

procedure TextWindowDrawLine(var state: TTextWindowState; lpos: integer; withoutFormatting, viewingFile: boolean);
	var
	    pp: char;
		lineY: integer;
		textOffset, textColor, textX,
		StyleXOff, StyleFG, StyleBG, StyleSp, StyleLJ, StyleRJ,
		StyleXDraw, StyleXCen, StyleYOff: integer;
	begin
		if XDat.Params[31] <= 0 then begin
			StyleXOff := XDat.Params[27] + 2;
			StyleXDraw := StyleXOff + 2;
			StyleXCen := 7;
			StyleLJ := 2;
			StyleRJ := 0;
			StyleYOff := XDat.Params[28];
			StyleSP := XDat.Params[THEME_START + 6];
			StyleFG := XDat.Params[THEME_START + 2];
			StyleBG := XDat.Params[THEME_START];			
		end else begin
			StyleXOff := XDat.Params[27] - 1;
			StyleXDraw := StyleXOff + 1;
			StyleXCen := -1;
			StyleLJ := 3;
			StyleRJ := -1;
			StyleYOff := XDat.Params[28] - 1;
			StyleSP := 15;
			StyleFG := 15;
			StyleBG := 0;
		end;

		with state do begin
			lineY := ((StyleYOff + lpos) - LinePos) + (XDat.Params[30] div 2) + 1;
			if lpos = LinePos then
				VideoWriteText(StyleXOff, lineY,
					AsColor(StyleSP,
						StyleBG), TextWindowStrInnerArrows)
			else
				VideoWriteText(StyleXOff, lineY,
					AsColor(StyleFG,
						StyleBG), TextWindowStrInnerEmpty);
			if (lpos > 0) and (lpos <= LineCount) then begin
				if withoutFormatting then begin
					VideoWriteText(StyleXDraw, lineY,
						AsColor(StyleFG,
							StyleBG), Lines[lpos]^);
				end else begin
					textOffset := 1;
					textColor := AsColor(XDat.Params[THEME_START + 2],
						StyleBG);
					textX := StyleXDraw;
					if Length(state.Lines[lpos]^) > 0 then begin
						case state.Lines[lpos]^[1] of
							'!': begin
								textOffset := Pos(';', Lines[lpos]^) + 1;
								VideoWriteText(textX + 2, lineY,
									AsColor(XDat.Params[THEME_START + 6],
										StyleBG), #16);
								textX := textX + 5;
								textColor := AsColor(XDat.Params[THEME_START + 1],
									StyleBG);
							end;
							':': begin
								textOffset := Pos(';', Lines[lpos]^) + 1;
								textColor := AsColor(XDat.Params[THEME_START + 1],
									StyleBG);
							end;
							'$': begin
								textOffset := 2;
								textColor := AsColor(XDat.Params[THEME_START + 1],
									StyleBG);
								Inc(textX, (XDat.Params[29] - (Length(state.Lines[lpos]^) + StyleXCen)) div 2);
							end;
							'@': begin
								textColor := AsColor(XDat.Params[THEME_START + 4],
									StyleBG);
							end;
							#212: begin
								textOffset := 4;
								if Ord(state.Lines[lpos]^[3]) < 64 then
									pp := Chr(Ord(state.Lines[lpos]^[3]))
								else
									pp := state.Lines[lpos]^[3];
								VideoWriteText(textX + StyleLJ - 3, lineY, Ord(state.Lines[lpos]^[2]), pp);
								textColor := AsColor(Ord(state.Lines[lpos]^[2]) and $0F, StyleBG);
								VideoWriteText(textX + StyleLJ - 2, lineY, textColor, ': ');
								Inc(textX, StyleLJ);
							end;
							#213: begin
								textOffset := 3;
								textColor := AsColor(Ord(state.Lines[lpos]^[2]) and $0F, StyleBG);
								Inc(textX, StyleLJ);
							end;
							#214: begin
								textOffset := 4;
								if Ord(state.Lines[lpos]^[3]) < 64 then
									pp := Chr(Ord(state.Lines[lpos]^[3]))
								else
									pp := state.Lines[lpos]^[3];
								Inc(textX, XDat.Params[29] - StyleXCen - 2 + StyleRJ);
								VideoWriteText(textX, lineY, Ord(state.Lines[lpos]^[2]), pp);
								textColor := AsColor(Ord(state.Lines[lpos]^[2]) and $0F, 
									StyleBG);								
								VideoWriteText(textX - 1, lineY, textColor, ':');
								Dec(textX, Length(Lines[lpos]^) - 1);
							end;
							#215: begin
								textOffset := 3;
								Inc(textX, XDat.Params[29] - Length(Lines[lpos]^) - StyleXCen - 2 + StyleRJ);
								textColor := AsColor(Ord(state.Lines[lpos]^[2]) and $0F, 
									StyleBG);
							end;
							#255: begin
								textOffset := 3;
								VideoWriteText(textX - 1, lineY,
									AsColor(XDat.Params[THEME_START + 3],
										StyleBG), state.Lines[lpos]^[2]);
								textColor := AsColor(XDat.Params[THEME_START + 6], 
									StyleBG);
							end;
						end;
					end;
					if textOffset > 0 then begin
						VideoWriteText(textX, lineY, textColor,
							Copy(Lines[lpos]^, textOffset,Length(Lines[lpos]^) - textOffset + 1));
					end;
				end;
			end else if (lpos = 0) or (lpos = (state.LineCount + 1)) then begin
				VideoWriteText(StyleXOff, lineY, AsColor(StyleFG,
					StyleBG), TextWindowStrInnerSep);
			end else if (lpos = -4) and viewingFile then begin
				VideoWriteText(StyleXOff, lineY,
					AsColor(XDat.Params[THEME_START + 6],
						StyleBG), '   Use            to view text,');
				VideoWriteText(StyleXOff + 7, lineY,
					AsColor(XDat.Params[THEME_START + 1],
						StyleBG), #24' '#25', Enter');
			end;
		end;
	end;

procedure TextWindowDraw(var state: TTextWindowState; withoutFormatting, viewingFile: boolean);
	var
		i: integer;
	begin
		if XDat.Params[31] <= 0 then begin
			for i := 0 to (XDat.Params[30] - 4) do
				TextWindowDrawLine(state, state.LinePos - (XDat.Params[30] div 2) + i + 2,
					withoutFormatting, viewingFile);
			TextWindowDrawTitle(AsColor(XDat.Params[THEME_START + 2],
				XDat.Params[THEME_START]), state.Title);
		end else begin
			for i := 0 to (XDat.Params[30] - 1) do
				TextWindowDrawLine(state, state.LinePos - (XDat.Params[30] div 2) + i,
					withoutFormatting, viewingFile);
		end;
	end;

procedure TextWindowAppend(var state: TTextWindowState; line: TTextWindowLine);
	begin
		with state do begin
			LineCount := LineCount + 1;
			New(Lines[LineCount]);
			Lines[LineCount]^ := line;
		end;
	end; 

procedure TextWindowFree(var state: TTextWindowState);
	begin
		with state do begin
			while LineCount > 0 do begin
				Dispose(Lines[LineCount]);
				LineCount := LineCount - 1;
			end;
		end;
	end;

procedure TextWindowSelect(var state: TTextWindowState; flags: byte);
	var
		newLinePos: integer;
		viewingFile, strictShift: boolean;
		iLine, iChar: integer;
		pointerStr, qStr: string[20];
		c: char;
	label LabelMatched;
	label LabelNotMatched;
	begin
		viewingFile := (flags and TWS_VIEWING_FILE) <> 0;
		if XDat.Params[9] > 0 then begin
			c := #2;
			qStr := ''
		end else begin
			c := ' ';
			qStr := 'or SPACE '
		end;
		with state do begin
			TextWindowRejected := false;
			Hyperlink := '';
			TextWindowDraw(state, false, viewingFile);
			repeat
{$IFDEF SDL2}
				TimerSysIdle(IMUntilFrame);
{$ENDIF}
				InputUpdate;
				if c = ' ' then
					strictShift := InputShiftPressed
				else
					strictShift := false;
				newLinePos := LinePos;
				if InputDeltaY <> 0 then begin
					Inc(newLinePos, InputDeltaY);
				end else if strictShift or (InputKeyPressed = KEY_ENTER) or (InputKeyPressed = c) then begin
					InputShiftAccepted := true;
					if ((flags and TWS_IGNORE_HYPERLINKS) = 0) and ((Lines[LinePos]^[1]) = '!') then begin
						pointerStr := Copy(Lines[LinePos]^, 2, Length(Lines[LinePos]^) - 1);

						if Pos(';', pointerStr) > 0 then begin
							pointerStr := Copy(pointerStr, 1, Pos(';', pointerStr) - 1);
						end;

						if pointerStr[1] = '-' then begin
							Delete(pointerStr, 1, 1);
							TextWindowFree(state);
							TextWindowOpenFile(pointerStr, state, false, false);
							if state.LineCount = 0 then
								exit
							else begin
								viewingFile := true;
								newLinePos := LinePos;
								TextWindowDraw(state, false, viewingFile);
								InputKeyPressed := #0;
								strictShift := false;
							end;
						end else begin
							if (flags and TWS_HYPERLINK_AS_SELECT) <> 0 then begin
								Hyperlink := pointerStr;
							end else begin
								pointerStr := ':' + pointerStr;
								for iLine := 1 to LineCount do begin
									if Length(pointerStr) > Length(Lines[iLine]^) then begin
									end else begin
										for iChar := 1 to Length(pointerStr) do begin
											if UpCase(pointerStr[iChar]) <> UpCase(Lines[iLine]^[iChar]) then
												goto LabelNotMatched;
										end;
										newLinePos := iLine;
										InputKeyPressed := #0;
										strictShift := false;
										goto LabelMatched;
									LabelNotMatched:
									end;
								end;
							end;
						end;
					end;
				end else begin
					if InputKeyPressed = KEY_PAGE_UP then begin
						newLinePos := LinePos - XDat.Params[30] + 4;
					end else if InputKeyPressed = KEY_PAGE_DOWN then begin
						newLinePos := LinePos + XDat.Params[30] - 4;
					end;
				end;

			LabelMatched:
				if newLinePos < 1 then
					newLinePos := 1
				else if newLinePos > state.LineCount then
					newLinePos := LineCount;

				if newLinePos <> LinePos then begin
					LinePos := newLinePos;
					TextWindowDraw(state, false, viewingFile);
					if (Lines[LinePos]^[1]) = '!' then
						if (flags and TWS_HYPERLINK_AS_SELECT) <> 0 then
							TextWindowDrawTitle(AsColor(XDat.Params[THEME_START + 2],
								XDat.Params[THEME_START]),
								#17'Press ENTER ' + qStr + 'to select'#16)
						else
							TextWindowDrawTitle(AsColor(XDat.Params[THEME_START + 2],
								XDat.Params[THEME_START]),
								#17'Press ENTER for more info'#16);
				end;
				if InputJoystickMoved then begin
					Delay(35);
				end;
						until (InputKeyPressed = KEY_ESCAPE) or (InputKeyPressed = KEY_ENTER) or strictShift or (InputKeyPressed = c);
			if InputKeyPressed = KEY_ESCAPE then begin
				InputKeyPressed := #0;
				TextWindowRejected := true;
			end;
		end;
	end;

procedure TextWindowSort(var state: TTextWindowState; fromIdx, toIdx: integer);
	var
		i, j: integer;
		smallestIdx: integer;

	procedure Swap(var a, b: PTTextWindowLine);
		var
			c: PTTextWindowLine;
		begin
			c := a;
			a := b;
			b := c;
		end;

	{ Returns the location of the pivot after separating. }
	function Partition(var state: TTextWindowState; low: integer;
		high: integer): integer;
	var
		pivot: PTTextWindowLine;
		i, j: integer;
	begin
		{ Choose a random pivot. A cannae be bothered to do anything
		  faster/more sophisticated. }
		pivot := state.Lines[Random(high-low) + low];
		i := low;
		j := high;

	    repeat
			while state.Lines[i]^ < pivot^ do Inc(i);
			while state.Lines[j]^ > pivot^ do Dec(j);

			if i <= j then begin
				Swap(state.Lines[i], state.Lines[j]);

				Inc(i);
				Dec(j);
	    	end;
		until i > j;

		Partition := i;
	end;

	procedure Quicksort(var state: TTextWindowState; low: integer;
		high: integer);
	var
		pivotPt: integer;
	begin
		if low < high then begin
			pivotPt := partition(state, low, high);
			Quicksort(state, low, pivotPt-1);
			Quicksort(state, pivotPt, high);
		end;
	end;

	begin
		if fromIdx < 1 then fromIdx := 1;
		if toIdx > state.LineCount then toIdx := state.LineCount;
		Quicksort(state, fromIdx, toIdx);
	end;

procedure TextWindowOpenFile(filename: TFilenameString; var state: TTextWindowState; editing, showError: boolean);
	var
		tf: text;
		i: integer;
		retVal: boolean;
	begin
		with state do begin
			retVal := true;
			for i := 1 to Length(filename) do
				retVal := retVal and (filename[i] <> '.');
			if retVal then
				filename := filename + '.HLP';

			if filename[1] = '*' then
				filename := Copy(filename, 2, Length(filename) - 1);

			TextWindowInitState(state);

			AssignFSysText(tf, filename);
			Reset(tf);
			while (IOResult = 0) and (not Eof(tf)) do begin
				Inc(LineCount);
				New(Lines[LineCount]);
				ReadLn(tf, Lines[LineCount]^);
			end;
			Close(tf);
		end;
	end;

procedure TextWindowDisplayFile(filename: TFilenameString; title: TTextWindowLine);
	var
		state: TTextWindowState;
	begin
		state.Title := title;
		TextWindowOpenFile(filename, state, false, false);
		state.Selectable := false;
		if state.LineCount > 0 then begin
			TextWindowDrawOpen(state);
			TextWindowSelect(state, TWS_VIEWING_FILE);
			TextWindowDrawClose(state);
		end;
		TextWindowFree(state);
	end;

procedure TextWindowInit;
	var
		i, max: integer;
	begin
		if XDat.Params[31] > 4 then XDat.Params[31] := 0;
		if XDat.Params[31] <= 0 then begin
			max := XDat.Params[29] - 5;
			TextWindowStrInnerEmpty[0] := Chr(max);
			TextWindowStrInnerLine[0] := Chr(max);
			for i := 1 to max do begin
				TextWindowStrInnerEmpty[i] := ' ';
				TextWindowStrInnerLine[i] := #205;
			end;
			TextWindowStrTop    := #198#209 + TextWindowStrInnerLine  + #209#181;
			TextWindowStrBottom := #198#207 + TextWindowStrInnerLine  + #207#181;
			TextWindowStrSep    :=  ' '#198 + TextWindowStrInnerLine  + #181' ';
			TextWindowStrText   :=  ' '#179 + TextWindowStrInnerEmpty + #179' ';
			TextWindowStrInnerArrows := TextWindowStrInnerEmpty;
			TextWindowStrInnerArrows[1] := #16;
			TextWindowStrInnerArrows[Length(TextWindowStrInnerArrows)] := #17;
			TextWindowStrInnerSep := TextWindowStrInnerEmpty;
		end else begin
			max := XDat.Params[29] + 1;
			TextWindowStrInnerEmpty[0] := Chr(max);
			TextWindowStrTop[0] := Chr(max);
			TextWindowStrBottom[0] := Chr(max);
			for i := 3 to (max - 2) do begin
				TextWindowStrInnerEmpty[i] := ' ';
				TextWindowStrTop[i] := #223;
				TextWindowStrBottom[i] := #220;
			end;
			TextWindowStrTop[1] := #220;
			TextWindowStrTop[2] := #220;
			TextWindowStrTop[max - 1] := #220;
			TextWindowStrTop[max] := #220;
			TextWindowStrBottom[1] := #223;
			TextWindowStrBottom[2] := #223;
			TextWindowStrBottom[max - 1] := #223;
			TextWindowStrBottom[max] := #223;
			TextWindowStrInnerEmpty[1] := #221;
			TextWindowStrInnerEmpty[2] := #32;
			TextWindowStrInnerEmpty[max - 1] := #32;
			TextWindowStrInnerEmpty[max] := #222;
			TextWindowStrSep := TextWindowStrInnerEmpty;
			TextWindowStrText := TextWindowStrInnerEmpty;
			TextWindowStrInnerArrows := TextWindowStrInnerEmpty;
			TextWindowStrInnerSep := TextWindowStrInnerEmpty;
			case XDat.Params[31] of
				1: TextWindowStrTop[1] := #219;
				2: TextWindowStrTop[max] := #219;
				3: TextWindowStrBottom[1] := #219;
				4: TextWindowStrBottom[max] := #219;
			end;
		end;		
		for i := 1 to (max div 5) do
			TextWindowStrInnerSep[i * 5 + ((max mod 5) shr 1)] := #7;
	end;

begin
end.
