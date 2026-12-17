namespace JBLControl.Windows;

public enum AppLanguage
{
    English,
    Polish,
}

/// <summary>English / Polish localization. Keeps Deep, Punchy, EQ options, and Firmware in English.</summary>
public static class L10n
{
    public static bool IsPolish => Preferences.Shared.Language == "pl";

    public static string T(string en, string pl) => IsPolish ? pl : en;

    public static string BassMode(string mode) => mode == "Off" ? T("Off", "Wył.") : mode;

    public static string BatteryLabel(int level, bool charging) =>
        charging ? T($"Battery {level}%, charging", $"Bateria {level}%, ładowanie") : T($"Battery {level}%", $"Bateria {level}%");

    public static string BatteryDetail(int level, bool charging) =>
        $"{level}%{(charging ? T(", charging", ", ładowanie") : "")}";
}
