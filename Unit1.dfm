object Form1: TForm1
  Left = 0
  Top = 0
  Caption = 'Planetary Transits'
  ClientHeight = 441
  ClientWidth = 624
  Color = clBtnFace
  Font.Charset = DEFAULT_CHARSET
  Font.Color = clWindowText
  Font.Height = -12
  Font.Name = 'Segoe UI'
  Font.Style = []
  OnCreate = FormCreate
  TextHeight = 15
  object Panel1: TPanel
    Left = 0
    Top = 0
    Width = 624
    Height = 41
    Align = alTop
    TabOrder = 0
    object Label1: TLabel
      Left = 16
      Top = 13
      Width = 33
      Height = 15
      Caption = 'FROM'
    end
    object Label2: TLabel
      Left = 161
      Top = 13
      Width = 15
      Height = 15
      Caption = 'TO'
    end
    object Label3: TLabel
      Left = 320
      Top = 13
      Width = 58
      Height = 15
      Caption = 'TIMEZONE'
    end
    object dtpStart: TDateTimePicker
      Left = 56
      Top = 8
      Width = 97
      Height = 23
      Date = 46017.000000000000000000
      Time = 0.384946458332706200
      TabOrder = 0
    end
    object dtpEnd: TDateTimePicker
      Left = 192
      Top = 8
      Width = 97
      Height = 23
      Date = 46017.000000000000000000
      Time = 0.384946458332706200
      TabOrder = 1
    end
    object edtTimeZone: TEdit
      Left = 392
      Top = 10
      Width = 41
      Height = 23
      TabOrder = 2
      Text = '-3'
    end
    object btnRun: TButton
      Left = 488
      Top = 9
      Width = 75
      Height = 25
      Caption = 'Calculate'
      TabOrder = 3
      OnClick = btnRunClick
    end
  end
  object MemoLog: TMemo
    Left = 0
    Top = 41
    Width = 624
    Height = 400
    Align = alClient
    Font.Charset = DEFAULT_CHARSET
    Font.Color = clWindowText
    Font.Height = -12
    Font.Name = 'Courier New'
    Font.Style = []
    Lines.Strings = (
      'MemoLog')
    ParentFont = False
    ScrollBars = ssBoth
    TabOrder = 1
  end
end
