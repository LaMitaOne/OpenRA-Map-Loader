unit Unit1;
{==============================================================================*
 *  OpenRA Map Sample Viewer v1.0 - Minimal VCL Preview & Inspector
 *------------------------------------------------------------------------------
 *  Module : Unit1
 *  Type   : VCL Desktop Sample Viewer for uOpenRAMapLoader
 *  Author : Lara Miriam Tamy Reschke / LamitaOne
 *------------------------------------------------------------------------------
 *  Description:
 *  This unit provides a lightweight VCL sample application demonstrating how
 *  to discover, load, and inspect OpenRA maps using uOpenRAMapLoader. It scans
 *  a selected folder for .oramap archives and unpacked map directories, lists
 *  available entries in a sidebar, and prints core map metadata (title,
 *  tileset, grid dimensions, playable bounds, tile count, and up to 50 actor
 *  entries) into a read-only summary memo.
 *
 *  Terrain cells are decoded from column-major map.bin data into a 1:1
 *  offscreen TBitmap using deterministic color hashing per (TileID, TileIndex)
 *  pair without requiring external OpenRA sprite assets. Playable map bounds
 *  are outlined in yellow and actor coordinates are plotted in red before
 *  integer-scaled rendering onto a TPaintBox. Moving the cursor over the map
 *  maps screen coordinates back to the exact grid cell and updates a live
 *  status label with cell coordinates, TileID, TileIndex, border/playable
 *  state, and any actors placed on that cell.
 *==============================================================================}




interface

uses
  Winapi.Windows, Winapi.Messages, System.SysUtils, System.Variants, System.Classes,
  System.IOUtils, Vcl.Graphics, Vcl.Controls, Vcl.Forms, Vcl.Dialogs,
  Vcl.StdCtrls, Vcl.ExtCtrls, uOpenRAMapLoader;

type
  TForm1 = class(TForm)
    procedure FormCreate(Sender: TObject);
  private
    FList: TListBox;
    FMemo: TMemo;
    FPaint: TPaintBox;
    FBtnFolder: TButton;
    FHoverLabel: TLabel;
    FBitmap: TBitmap;
    FMaps: TArray<string>;
    FData: TOpenRAMapData;
    FHasMap: Boolean;
    FLastHoverCell: TPoint;
    procedure FormDestroyHandler(Sender: TObject);
    procedure BtnFolderClick(Sender: TObject);
    procedure ListClick(Sender: TObject);
    procedure PaintMap(Sender: TObject);
    procedure PaintMouseMove(Sender: TObject; Shift: TShiftState; X, Y: Integer);
    procedure PaintMouseLeave(Sender: TObject);
    procedure LoadFolder(const Folder: string);
    procedure RebuildBitmap;
    function CalcDrawRect(out DrawRect: TRect): Boolean;
  public
    { Public declarations }
  end;

var
  Form1: TForm1;

implementation

{$R *.dfm}

{$Q-}
{$R-}
// Maps each (TileID, TileIndex) pair to a deterministic preview color
// so terrain structure is visible without loading OpenRA sprite assets.
function TileToColor(const T: TOpenRATile): TColor;
var
  H: Cardinal;
begin
  H := Cardinal(T.TileID) * Cardinal(2654435761) xor Cardinal(T.TileIndex) * Cardinal(40503);
  Result := RGB(
    45 + (H and $7F),
    55 + ((H shr 8) and $7F),
    45 + ((H shr 16) and $7F)
  );
end;



procedure TForm1.FormCreate(Sender: TObject);
var
  LeftPanel, RightPanel: TPanel;
begin
  Caption := 'OpenRA Map Sample Viewer';
  Width := 1000;
  Height := 680;
  // Hook OnDestroy in code so the default .dfm requires no extra events.
  OnDestroy := FormDestroyHandler;

  FBitmap := TBitmap.Create;
  FLastHoverCell := Point(-1, -1);

  // Left sidebar: folder picker, map list, and metadata summary.
  LeftPanel := TPanel.Create(Self);
  LeftPanel.Parent := Self;
  LeftPanel.Align := alLeft;
  LeftPanel.Width := 300;
  LeftPanel.BevelOuter := bvNone;

  FBtnFolder := TButton.Create(Self);
  FBtnFolder.Parent := LeftPanel;
  FBtnFolder.Align := alTop;
  FBtnFolder.Height := 32;
  FBtnFolder.Caption := 'Select map folder...';
  FBtnFolder.OnClick := BtnFolderClick;

  FMemo := TMemo.Create(Self);
  FMemo.Parent := LeftPanel;
  FMemo.Align := alBottom;
  FMemo.Height := 260;
  FMemo.ReadOnly := True;
  FMemo.ScrollBars := ssVertical;

  FList := TListBox.Create(Self);
  FList.Parent := LeftPanel;
  FList.Align := alClient;
  FList.OnClick := ListClick;

  // Right area: scaled map preview with a live hover status label underneath.
  RightPanel := TPanel.Create(Self);
  RightPanel.Parent := Self;
  RightPanel.Align := alClient;
  RightPanel.BevelOuter := bvNone;

  FHoverLabel := TLabel.Create(Self);
  FHoverLabel.Parent := RightPanel;
  FHoverLabel.Align := alBottom;
  FHoverLabel.AutoSize := False;
  FHoverLabel.Height := 26;
  FHoverLabel.Layout := tlCenter;
  FHoverLabel.AlignWithMargins := True;
  FHoverLabel.Margins.SetBounds(8, 2, 8, 4);
  FHoverLabel.Caption := 'Move the mouse over the map...';

  FPaint := TPaintBox.Create(Self);
  FPaint.Parent := RightPanel;
  FPaint.Align := alClient;
  FPaint.OnPaint := PaintMap;
  FPaint.OnMouseMove := PaintMouseMove;
  FPaint.OnMouseLeave := PaintMouseLeave;

  // Scan the executable directory on startup.
  LoadFolder(ExtractFilePath(ParamStr(0)));
end;

procedure TForm1.FormDestroyHandler(Sender: TObject);
begin
  FBitmap.Free;
end;

procedure TForm1.BtnFolderClick(Sender: TObject);
var
  Dlg: TFileOpenDialog;
begin
  Dlg := TFileOpenDialog.Create(Self);
  try
    Dlg.Options := [fdoPickFolders, fdoPathMustExist];
    if Dlg.Execute then
      LoadFolder(Dlg.FileName);
  finally
    Dlg.Free;
  end;
end;

// Populates the list box with all .oramap archives and map folders found.
procedure TForm1.LoadFolder(const Folder: string);
var
  P: string;
begin
  FMaps := ListOpenRAMaps(Folder);
  FList.Items.BeginUpdate;
  try
    FList.Clear;
    for P in FMaps do
      FList.Items.Add(TPath.GetFileName(P));
  finally
    FList.Items.EndUpdate;
  end;
  FMemo.Lines.Text := Format('Folder: %s'#13#10'Maps found: %d', [Folder, Length(FMaps)]);
end;

// Loads the selected map, writes metadata to the memo, and rebuilds the preview bitmap.
procedure TForm1.ListClick(Sender: TObject);
var
  Err: string;
  I, Limit: Integer;
begin
  if (FList.ItemIndex < 0) or (FList.ItemIndex > High(FMaps)) then
    Exit;

  FLastHoverCell := Point(-1, -1);
  FHasMap := LoadOpenRAMap(FMaps[FList.ItemIndex], FData, Err);
  if not FHasMap then
  begin
    FMemo.Lines.Text := 'Error: ' + Err;
    FHoverLabel.Caption := 'No map loaded.';
    FPaint.Invalidate;
    Exit;
  end;

  FMemo.Lines.BeginUpdate;
  try
    FMemo.Clear;
    FMemo.Lines.Add('Title: ' + FData.Title);
    FMemo.Lines.Add('Tileset: ' + FData.Tileset);
    FMemo.Lines.Add(Format('Size: %d x %d', [FData.MapW, FData.MapH]));
    FMemo.Lines.Add(Format('Bounds: %d, %d (%d x %d)',
      [FData.BoundsX, FData.BoundsY, FData.BoundsW, FData.BoundsH]));
    FMemo.Lines.Add(Format('Tiles: %d', [Length(FData.Tiles)]));
    FMemo.Lines.Add(Format('Actors: %d', [Length(FData.Actors)]));
    FMemo.Lines.Add('---');

    // Cap the preview list at 50 actors to keep the memo responsive on large maps.
    Limit := Length(FData.Actors) - 1;
    if Limit > 49 then
      Limit := 49;
    for I := 0 to Limit do
      FMemo.Lines.Add(Format('%s @ (%d, %d)',
        [FData.Actors[I].ActorType, FData.Actors[I].CellX, FData.Actors[I].CellY]));
  finally
    FMemo.Lines.EndUpdate;
  end;

  RebuildBitmap;
  FHoverLabel.Caption := 'Move the mouse over the map...';
  FPaint.Invalidate;
end;

// Renders a 1:1 pixel-per-cell offscreen bitmap (tiles, yellow bounds, red actors).
// OpenRA stores map.bin tiles in column-major order (outer X, inner Y).
procedure TForm1.RebuildBitmap;
var
  X, Y, Idx: Integer;
  A: TOpenRAActor;
begin
  FBitmap.PixelFormat := pf24bit;
  FBitmap.SetSize(FData.MapW, FData.MapH);

  Idx := 0;
  for X := 0 to FData.MapW - 1 do
    for Y := 0 to FData.MapH - 1 do
    begin
      FBitmap.Canvas.Pixels[X, Y] := TileToColor(FData.Tiles[Idx]);
      Inc(Idx);
    end;

  // Outline the playable map bounds in yellow.
  FBitmap.Canvas.Brush.Style := bsClear;
  FBitmap.Canvas.Pen.Color := clYellow;
  FBitmap.Canvas.Rectangle(
    FData.BoundsX,
    FData.BoundsY,
    FData.BoundsX + FData.BoundsW,
    FData.BoundsY + FData.BoundsH
  );

  // Mark each actor cell in red.
  for A in FData.Actors do
    if (A.CellX >= 0) and (A.CellX < FData.MapW) and
       (A.CellY >= 0) and (A.CellY < FData.MapH) then
      FBitmap.Canvas.Pixels[A.CellX, A.CellY] := clRed;
end;

// Computes the centered integer-scaled target rectangle shared by painting and hit-testing.
function TForm1.CalcDrawRect(out DrawRect: TRect): Boolean;
var
  Scale, DrawW, DrawH, OffX, OffY: Integer;
begin
  Result := FHasMap and (FBitmap.Width > 0) and (FBitmap.Height > 0) and
    (FPaint.Width > 0) and (FPaint.Height > 0);
  if not Result then
    Exit;

  Scale := FPaint.Width div FBitmap.Width;
  if (FPaint.Height div FBitmap.Height) < Scale then
    Scale := FPaint.Height div FBitmap.Height;
  if Scale < 1 then
    Scale := 1;

  DrawW := FBitmap.Width * Scale;
  DrawH := FBitmap.Height * Scale;
  OffX := (FPaint.Width - DrawW) div 2;
  OffY := (FPaint.Height - DrawH) div 2;
  DrawRect := Rect(OffX, OffY, OffX + DrawW, OffY + DrawH);
end;

procedure TForm1.PaintMap(Sender: TObject);
var
  DrawRect: TRect;
begin
  FPaint.Canvas.Brush.Color := clBtnShadow;
  FPaint.Canvas.FillRect(FPaint.ClientRect);

  if CalcDrawRect(DrawRect) then
    FPaint.Canvas.StretchDraw(DrawRect, FBitmap);
end;

// Converts cursor coordinates back into map cell coordinates and updates FHoverLabel.
procedure TForm1.PaintMouseMove(Sender: TObject; Shift: TShiftState; X, Y: Integer);
var
  DrawRect: TRect;
  CellX, CellY, Idx: Integer;
  T: TOpenRATile;
  A: TOpenRAActor;
  ActorsText, BoundsText: string;
  InBounds: Boolean;
begin
  if not CalcDrawRect(DrawRect) or not PtInRect(DrawRect, Point(X, Y)) then
  begin
    if FLastHoverCell.X <> -1 then
    begin
      FLastHoverCell := Point(-1, -1);
      FHoverLabel.Caption := 'Outside map';
    end;
    Exit;
  end;

  CellX := MulDiv(X - DrawRect.Left, FData.MapW, DrawRect.Width);
  CellY := MulDiv(Y - DrawRect.Top, FData.MapH, DrawRect.Height);
  if (CellX < 0) or (CellX >= FData.MapW) or (CellY < 0) or (CellY >= FData.MapH) then
    Exit;

  // Skip redundant label updates while moving inside the same cell.
  if (CellX = FLastHoverCell.X) and (CellY = FLastHoverCell.Y) then
    Exit;
  FLastHoverCell := Point(CellX, CellY);

  // Column-major index matching OpenRA's map.bin tile layout.
  Idx := CellX * FData.MapH + CellY;
  T := FData.Tiles[Idx];

  InBounds := (CellX >= FData.BoundsX) and (CellX < FData.BoundsX + FData.BoundsW) and
              (CellY >= FData.BoundsY) and (CellY < FData.BoundsY + FData.BoundsH);
  if InBounds then
    BoundsText := 'playable'
  else
    BoundsText := 'border';

  ActorsText := '';
  for A in FData.Actors do
    if (A.CellX = CellX) and (A.CellY = CellY) then
    begin
      if ActorsText <> '' then
        ActorsText := ActorsText + ', ';
      ActorsText := ActorsText + A.ActorType;
    end;

  if ActorsText <> '' then
    FHoverLabel.Caption := Format('Cell (%d, %d) | TileID: %d | Index: %d | %s | Actors: %s',
      [CellX, CellY, T.TileID, T.TileIndex, BoundsText, ActorsText])
  else
    FHoverLabel.Caption := Format('Cell (%d, %d) | TileID: %d | Index: %d | %s',
      [CellX, CellY, T.TileID, T.TileIndex, BoundsText]);
end;

procedure TForm1.PaintMouseLeave(Sender: TObject);
begin
  FLastHoverCell := Point(-1, -1);
  if FHasMap then
  FHoverLabel.Caption := 'Move the mouse over the map...';
end;
end.
