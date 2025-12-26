unit Unit1;

interface

uses
  Winapi.Windows, Winapi.Messages, System.SysUtils, System.Variants, System.Classes, Vcl.Graphics,
  Vcl.Controls, Vcl.Forms, Vcl.Dialogs, Vcl.StdCtrls, Vcl.ComCtrls, Vcl.ExtCtrls,
  System.Math, System.DateUtils, System.Generics.Collections, System.Generics.Defaults;

type
  // ---------------------------------------------------------------------------
  // DATA STRUCTURES
  // ---------------------------------------------------------------------------

  // Cache for planetary position
  TBodyState = record
    JD: Double;
    Lon: Double;          // Longitude (0..360)
    Lat: Double;          // Latitude
    SpdLon: Double;       // Speed in Longitude
    Dec: Double;          // Declination
    SpdDec: Double;       // Speed in Declination
  end;

  // Represents a calculated astronomical event
  TTransitEvent = record
    JD: Double;
    LocalTime: TDateTime;
    EventType: Integer;   // 0 = Aspect, 1 = Ingress, 2 = Station
    BodyA: Integer;
    BodyB: Integer;       // Planet B, Target Sign, or Direction (0=Dir, 1=Rx)
    AspectID: Integer;
    Orb: Double;
  end;

  TForm1 = class(TForm)
    Panel1: TPanel;
    dtpStart: TDateTimePicker;
    dtpEnd: TDateTimePicker;
    MemoLog: TMemo;
    btnRun: TButton;
    edtTimeZone: TEdit;
    Label1: TLabel;
    Label2: TLabel;
    procedure btnRunClick(Sender: TObject);
    procedure FormCreate(Sender: TObject);
  private
    function ComputeTransits(StartDate, EndDate: TDateTime; TimeZone: Double): TArray<TTransitEvent>;
  public
  end;

var
  Form1: TForm1;

implementation

{$R *.dfm}

// =============================================================================
// SWISS EPHEMERIS CONFIGURATION
// =============================================================================
const
  SE_SUN = 0; SE_MOON = 1; SE_MERCURY = 2; SE_VENUS = 3; SE_MARS = 4;
  SE_JUPITER = 5; SE_SATURN = 6; SE_URANUS = 7; SE_NEPTUNE = 8; SE_PLUTO = 9;

  SEFLG_SWIEPH = 2;
  SEFLG_SPEED = 256;
  SEFLG_EQUATORIAL = 2048;
  SE_GREG_CAL = 1;

  PLANET_NAMES: array[0..9] of string = ('SUN', 'MOON', 'MER', 'VEN', 'MAR', 'JUP', 'SAT', 'URA', 'NEP', 'PLU');
  SIGN_NAMES: array[0..11] of string = ('ARI', 'TAU', 'GEM', 'CAN', 'LEO', 'VIR', 'LIB', 'SCO', 'SAG', 'CAP', 'AQU', 'PIS');

  // Indices: 0..7 (Lon), 8=PAR, 9=CPA, 10=SSX (Lon)
  ASP_NAMES: array[0..10] of string = ('CJN', 'SSQ', 'SXT', 'SQR', 'TRI', 'SQQ', 'QCX', 'OPO', 'PAR', 'CPA', 'SSX');
  ASP_ANGLES: array[0..10] of Double = (0, 45, 60, 90, 120, 135, 150, 180, 0, 0, 30);

  DLL_NAME = 'swedll32.dll';

// =============================================================================
// DLL IMPORTS
// =============================================================================
function swe_julday(year, month, day: Integer; hour: Double; gregflag: Integer): Double; stdcall; external DLL_NAME name '_swe_julday@24';
procedure swe_set_ephe_path(path: PAnsiChar); stdcall; external DLL_NAME name '_swe_set_ephe_path@4';
function swe_calc_ut(tjd: Double; ipl: Integer; iflag: Integer; var xx: Double; serr: PAnsiChar): Integer; stdcall; external DLL_NAME name '_swe_calc_ut@24';

// =============================================================================
// MATH & FORMATTING
// =============================================================================

function Norm360(Val: Double): Double;
begin
  Result := Val - 360.0 * Floor(Val / 360.0);
  if Result < 0 then Result := Result + 360.0;
end;

function Wrap180(Val: Double): Double;
begin
  Result := Val - 360.0 * Floor((Val + 180.0) / 360.0);
end;

function FormatZodiac(Degree, Speed: Double): string;
var
  d, m, s, signIdx: Integer;
  absDeg: Double;
  RetroMarker: string;
begin
  absDeg := Norm360(Degree);
  signIdx := Trunc(absDeg / 30);
  absDeg := Frac(absDeg / 30.0) * 30.0;
  d := Trunc(absDeg); absDeg := (absDeg - d) * 60;
  m := Trunc(absDeg); absDeg := (absDeg - m) * 60;
  s := Round(absDeg);
  if s >= 60 then begin s := 0; Inc(m); end;
  if m >= 60 then begin m := 0; Inc(d); end;

  if Speed < 0 then RetroMarker := 'r' else RetroMarker := '';

  if RetroMarker <> '' then
     Result := Format('%2d°%2.2d''%2.2d"%s %s', [d, m, s, RetroMarker, SIGN_NAMES[signIdx]])
  else
     Result := Format('%2d°%2.2d''%2.2d" %s', [d, m, s, SIGN_NAMES[signIdx]]);
end;

function FormatDeclination(Degree: Double): string;
var
  d, m, s: Integer;
  ns: Char;
  val: Double;
begin
  if Degree < 0 then ns := 'S' else ns := 'N';
  val := Abs(Degree);
  d := Trunc(val); val := (val - d) * 60;
  m := Trunc(val); val := (val - m) * 60;
  s := Round(val);
  if s >= 60 then begin s := 0; Inc(m); end;
  if m >= 60 then begin m := 0; Inc(d); end;
  Result := Format('%2d°%s%2.2d''%2.2d"', [d, ns, m, s]);
end;

// =============================================================================
// ENGINE
// =============================================================================

procedure GetBodyState(JD: Double; Body: Integer; out P: TBodyState);
var x: array[0..5] of Double; err: array[0..255] of AnsiChar;
begin
  P.JD := JD;
  // Position + Speed
  if swe_calc_ut(JD, Body, SEFLG_SWIEPH or SEFLG_SPEED, x[0], @err[0]) >= 0 then
  begin P.Lon := x[0]; P.Lat := x[1]; P.SpdLon := x[3]; end;

  if swe_calc_ut(JD, Body, SEFLG_SWIEPH or SEFLG_SPEED or SEFLG_EQUATORIAL, x[0], @err[0]) >= 0 then
  begin P.Dec := x[1]; P.SpdDec := x[4]; end;
end;

function TForm1.ComputeTransits(StartDate, EndDate: TDateTime; TimeZone: Double): TArray<TTransitEvent>;
var
  JD_Start, JD_End, CurrentTime, TimeStep: Double;
  StateT1, StateT2: array[0..9] of TBodyState;
  i, j, asp: Integer;
  ResultList: TList<TTransitEvent>;

  Diff_T1, Diff_T2, TargetAngle, ExactTime: Double;

  // ---------------------------------------------------------------------------
  // SOLVER (Newton-Raphson + Bisection)
  // ---------------------------------------------------------------------------
  function FindExactTime(BodyA, BodyB: Integer; TargetVal: Double; T1, T2: Double; Mode: Integer): Double;
  // Mode 4 = Station (Speed = 0)
  var
    k: Integer;
    MidTime, FuncVal, RelSpeed, ValAtT1: Double;
    P1, P2, P1_Start, P2_Start: TBodyState;
  begin
    Result := T1;
    for k := 1 to 15 do
    begin
      MidTime := (T1 + T2) * 0.5;
      GetBodyState(MidTime, BodyA, P1);
      if (Mode < 3) and (Mode <> 4) then GetBodyState(MidTime, BodyB, P2);

      case Mode of
        0: begin FuncVal := Wrap180((P1.Lon - P2.Lon) - TargetVal); RelSpeed := P1.SpdLon - P2.SpdLon; end;
        1: begin FuncVal := P1.Dec - P2.Dec; RelSpeed := P1.SpdDec - P2.SpdDec; end;
        2: begin FuncVal := P1.Dec + P2.Dec; RelSpeed := P1.SpdDec + P2.SpdDec; end;
        3: begin FuncVal := Wrap180(Norm360(P1.Lon) - TargetVal); RelSpeed := P1.SpdLon; end;
        4: begin FuncVal := P1.SpdLon; RelSpeed := 1; end; // Find Zero Speed. No acceleration cached, force Bisection.
        else begin FuncVal := 0; RelSpeed := 1; end;
      end;

      if Abs(FuncVal) < 0.00001 then Exit(MidTime);
      // Newton Safety
      if Abs(RelSpeed) < 1E-6 then RelSpeed := 1E-6;

      // Bisection Logic Check
      GetBodyState(T1, BodyA, P1_Start);
      if (Mode < 3) and (Mode <> 4) then GetBodyState(T1, BodyB, P2_Start);

      case Mode of
        0: ValAtT1 := Wrap180((P1_Start.Lon - P2_Start.Lon) - TargetVal);
        1: ValAtT1 := P1_Start.Dec - P2_Start.Dec;
        2: ValAtT1 := P1_Start.Dec + P2_Start.Dec;
        3: ValAtT1 := Wrap180(Norm360(P1_Start.Lon) - TargetVal);
        4: ValAtT1 := P1_Start.SpdLon;
        else ValAtT1 := 0;
      end;

      if (ValAtT1 * FuncVal) <= 0 then T2 := MidTime else T1 := MidTime;
    end;
    Result := (T1 + T2) * 0.5;
  end;

  procedure RecordEvent(JD: Double; Typ, B1, B2, AIdx: Integer; ResidualOrb: Double);
  var E: TTransitEvent;
  begin
    if JD > JD_End then Exit;
    if JD >= JD_Start then
    begin
      E.JD := JD;
      E.LocalTime := (JD - 2415018.5) + (TimeZone / 24.0);
      E.EventType := Typ;
      E.BodyA := B1; E.BodyB := B2; E.AspectID := AIdx; E.Orb := ResidualOrb;
      ResultList.Add(E);
    end;
  end;

begin
  var Y, M, D, H, N, S, MS: Word;
  DecodeDate(StartDate, Y, M, D); DecodeTime(StartDate, H, N, S, MS);
  JD_Start := swe_julday(Y, M, D, (H + N/60.0 + S/3600.0) - TimeZone, SE_GREG_CAL);
  DecodeDate(EndDate, Y, M, D); DecodeTime(EndDate, H, N, S, MS);
  JD_End := swe_julday(Y, M, D, (H + N/60.0 + S/3600.0) - TimeZone, SE_GREG_CAL);

  ResultList := TList<TTransitEvent>.Create;
  CurrentTime := JD_Start - (2.0/24.0);
  TimeStep := 1.0 / 48.0;

  for i := 0 to 9 do GetBodyState(CurrentTime, i, StateT1[i]);

  while CurrentTime < JD_End do
  begin
    for i := 0 to 9 do GetBodyState(CurrentTime + TimeStep, i, StateT2[i]);

    // A. INGRESSES
    for i := 0 to 9 do
    begin
      var Sign1 := Trunc(Norm360(StateT1[i].Lon) / 30);
      var Sign2 := Trunc(Norm360(StateT2[i].Lon) / 30);
      if Sign1 <> Sign2 then
      begin
        TargetAngle := Sign2 * 30.0;
        if (Sign1 = 11) and (Sign2 = 0) then TargetAngle := 0;
        if (Sign1 = 0) and (Sign2 = 11) then TargetAngle := 0;
        ExactTime := FindExactTime(i, -1, TargetAngle, CurrentTime, CurrentTime + TimeStep, 3);
        RecordEvent(ExactTime, 1, i, Sign2, -1, 0);
      end;
    end;

    // B. STATIONS (Retrograde/Direct)
    // Only for Mercury(2) to Pluto(9). Sun/Moon never retrograde.
    for i := SE_MERCURY to SE_PLUTO do
    begin
       // If speed sign changed (one is + and other is -)
       if (StateT1[i].SpdLon * StateT2[i].SpdLon < 0) then
       begin
          // Determine type: If prev was Positive, now it's turning Retrograde (Rx)
          var DirectionID: Integer;
          if StateT1[i].SpdLon > 0 then DirectionID := 1 // Rx
          else DirectionID := 0; // Direct

          // Find exact moment where Speed = 0
          ExactTime := FindExactTime(i, -1, 0, CurrentTime, CurrentTime + TimeStep, 4);
          RecordEvent(ExactTime, 2, i, DirectionID, -1, 0);
       end;
    end;

    // C. ASPECTS
    for i := 0 to 9 do
      for j := i + 1 to 9 do
      begin
        for asp := 0 to 10 do
        begin
           if (asp = 8) or (asp = 9) then
           begin
              if asp = 8 then begin Diff_T1 := StateT1[i].Dec - StateT1[j].Dec; Diff_T2 := StateT2[i].Dec - StateT2[j].Dec; end
              else begin Diff_T1 := StateT1[i].Dec + StateT1[j].Dec; Diff_T2 := StateT2[i].Dec + StateT2[j].Dec; end;

              if (Diff_T1 * Diff_T2 < 0) then
                 RecordEvent(FindExactTime(i, j, 0, CurrentTime, CurrentTime + TimeStep, IfThen(asp=8, 1, 2)), 0, i, j, asp, 0);
           end
           else
           begin
              TargetAngle := ASP_ANGLES[asp];
              Diff_T1 := Wrap180((StateT1[i].Lon - StateT1[j].Lon) - TargetAngle);
              Diff_T2 := Wrap180((StateT2[i].Lon - StateT2[j].Lon) - TargetAngle);
              if (Diff_T1 * Diff_T2 < 0) and (Abs(Diff_T1) < 5) then
                 RecordEvent(FindExactTime(i, j, TargetAngle, CurrentTime, CurrentTime + TimeStep, 0), 0, i, j, asp, 0);

              if (TargetAngle > 0.1) and (TargetAngle < 179.9) then
              begin
                 Diff_T1 := Wrap180((StateT1[i].Lon - StateT1[j].Lon) - (-TargetAngle));
                 Diff_T2 := Wrap180((StateT2[i].Lon - StateT2[j].Lon) - (-TargetAngle));
                 if (Diff_T1 * Diff_T2 < 0) and (Abs(Diff_T1) < 5) then
                    RecordEvent(FindExactTime(i, j, -TargetAngle, CurrentTime, CurrentTime + TimeStep, 0), 0, i, j, asp, 0);
              end;
           end;
        end;
      end;

    StateT1 := StateT2;
    CurrentTime := CurrentTime + TimeStep;
  end;

  ResultList.Sort(TComparer<TTransitEvent>.Construct(
    function(const Left, Right: TTransitEvent): Integer
    begin
      if Left.JD < Right.JD then Result := -1
      else if Left.JD > Right.JD then Result := 1
      else Result := 0;
    end
  ));

  Result := ResultList.ToArray;
  ResultList.Free;
end;

// =============================================================================
// UI IMPLEMENTATION
// =============================================================================

procedure TForm1.FormCreate(Sender: TObject);
begin
  dtpStart.DateTime := Now;
  dtpEnd.DateTime := Now + 10;
  edtTimeZone.Text := '-3';
  swe_set_ephe_path(PAnsiChar(AnsiString('.')));
end;

procedure TForm1.btnRunClick(Sender: TObject);
var
  Events: TArray<TTransitEvent>;
  Ev: TTransitEvent;
  Line, StrPosA, StrPosB, StrAsp: string;
  Zone, CalculatedOrb: Double;
  BodyA, BodyB: TBodyState;
begin
  MemoLog.Clear;
  MemoLog.Lines.BeginUpdate;
  try
    if not TryStrToFloat(edtTimeZone.Text, Zone) then Zone := 0;

    Events := ComputeTransits(dtpStart.DateTime, dtpEnd.DateTime, Zone);

    MemoLog.Lines.Add('DATA/HORA - [PLANETS] - Pos. PLANET 1 - Pos. PLANET 2 - ORB');
    MemoLog.Lines.Add('------------------------------------------------------------------');

    for Ev in Events do
    begin
      GetBodyState(Ev.JD, Ev.BodyA, BodyA);

      // 1. STATION (NEW)
      if Ev.EventType = 2 then
      begin
         // BodyB holds direction: 0=Direct, 1=Retrograde
         var DirStr: string;
         if Ev.BodyB = 1 then DirStr := 'Rx' else DirStr := 'Dir';

         Line := Format('%s - [%s STATION %s] - %s - - 0,00000', [
            FormatDateTime('dd/mm/yyyy hh:nn:ss', Ev.LocalTime),
            PLANET_NAMES[Ev.BodyA],
            DirStr,
            FormatZodiac(BodyA.Lon, BodyA.SpdLon)
         ]);
      end
      // 2. INGRESS
      else if Ev.EventType = 1 then
      begin
         var DestSignName := SIGN_NAMES[Ev.BodyB];
         Line := Format('%s - [%s -> %s]  - %s -  - 0,00000', [
            FormatDateTime('dd/mm/yyyy hh:nn:ss', Ev.LocalTime),
            PLANET_NAMES[Ev.BodyA],
            DestSignName,
            FormatZodiac(BodyA.Lon, BodyA.SpdLon)
         ]);
      end
      // 3. ASPECT
      else
      begin
         GetBodyState(Ev.JD, Ev.BodyB, BodyB);
         StrAsp := ASP_NAMES[Ev.AspectID];

         if (Ev.AspectID = 8) or (Ev.AspectID = 9) then
         begin
            if Ev.AspectID = 8 then CalculatedOrb := Abs(BodyA.Dec - BodyB.Dec)
            else CalculatedOrb := Abs(BodyA.Dec + BodyB.Dec);

            StrPosA := FormatDeclination(BodyA.Dec);
            StrPosB := FormatDeclination(BodyB.Dec);
         end
         else
         begin
            var dist := Abs(Wrap180(BodyA.Lon - BodyB.Lon));
            var target := ASP_ANGLES[Ev.AspectID];
            CalculatedOrb := Abs(dist - target);

            StrPosA := FormatZodiac(BodyA.Lon, BodyA.SpdLon);
            StrPosB := FormatZodiac(BodyB.Lon, BodyB.SpdLon);
         end;

         Line := Format('%s - [%s %s %s] - %s - %s - %1.5f', [
            FormatDateTime('dd/mm/yyyy hh:nn:ss', Ev.LocalTime),
            PLANET_NAMES[Ev.BodyA],
            StrAsp,
            PLANET_NAMES[Ev.BodyB],
            StrPosA,
            StrPosB,
            CalculatedOrb
         ]);
      end;
      MemoLog.Lines.Add(Line);
    end;

  finally
    MemoLog.Lines.EndUpdate;
  end;
end;

end.
