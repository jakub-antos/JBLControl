using JBLControlKit.Windows;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;
using Microsoft.UI.Xaml.Documents;
using Microsoft.UI.Xaml.Media;
using Microsoft.UI.Xaml.Media.Imaging;

namespace JBLControl.Windows;

/// <summary>
/// The Settings and About pages of the main window, ported from Sources/JBLControl/Views/SettingsView.swift
/// with the same sections and wording (Windows terms where the Mac ones don't apply). Pages are rebuilt
/// from current state whenever it changes, which keeps them in step without bindings.
/// </summary>
public sealed class SettingsPages
{
    private readonly SpeakerManager speaker;
    private readonly KeepAwake keepAwake;
    private readonly Preferences prefs = Preferences.Shared;
    private readonly Func<XamlRoot?> xamlRoot;
    private readonly Action rebuild;
    private string? loginError;
    private bool copied;

    /// <param name="rebuild">Asks the host to rebuild the visible page (after a change made here).</param>
    public SettingsPages(SpeakerManager speaker, KeepAwake keepAwake, Func<XamlRoot?> xamlRoot, Action rebuild)
    {
        this.speaker = speaker;
        this.keepAwake = keepAwake;
        this.xamlRoot = xamlRoot;
        this.rebuild = rebuild;
    }

    // MARK: Settings (General, Speaker and Updates on the Mac)

    public void BuildSettings(Panel page)
    {
        page.Children.Add(Title(L10n.T("Settings", "Ustawienia")));

        if (speaker.Status == SpeakerStatus.Connected && speaker.Model?.HasBassBoost == true)
        {
            page.Children.Add(Header("Bass Boost Light"));
            var lightGrid = Toggle("Bass Boost Light",
                L10n.T("Turn the speaker's Bass Boost LED backlight on or off.",
                       "Włącza lub wyłącza podświetlenie LED przy Bass Boost na głośniku."),
                speaker.BassBoostLight ?? true, on => speaker.SetBassBoostLight(on));
            if (lightGrid.Children.OfType<ToggleSwitch>().FirstOrDefault() is { } ts)
                ts.IsEnabled = speaker.CanWrite && speaker.BassBoostLight is not null;
            page.Children.Add(Card(lightGrid));
        }

        page.Children.Add(Header(L10n.T("Auto power-off", "Automatyczne wyłączanie")));
        page.Children.Add(Card(Toggle(L10n.T("Keep speaker awake", "Nie usypiaj głośnika"),
            L10n.T($"Stops auto power-off by playing a brief, inaudible tone every {(int)KeepAwake.PingInterval.TotalMinutes} minutes while nothing is playing.",
                   $"Zapobiega auto-wyłączaniu, odtwarzając krótki niesłyszalny ton co {(int)KeepAwake.PingInterval.TotalMinutes} min w ciszy."),
            keepAwake.IsEnabled, on => keepAwake.IsEnabled = on)));
        if (keepAwake.State == KeepAwakeState.WaitingForOutput)
        {
            page.Children.Add(Note(L10n.T("⚠ Choose this speaker as your PC's sound output for this to work.",
                                          "⚠ Wybierz ten głośnik jako wyjście dźwięku komputera, aby to działało."), orange: true));
            var sound = new HyperlinkButton { Content = L10n.T("Open Sound settings", "Otwórz ustawienia dźwięku"), Padding = new Thickness(4, 0, 4, 0) };
            sound.Click += (_, _) => AppInfo.Open("ms-settings:sound");
            page.Children.Add(sound);
        }
        page.Children.Add(Note(L10n.T("Works with any JBL speaker while your PC is playing to it, not when a phone is the source. "
            + "The speaker stays on and keeps using battery until you turn this off.",
            "Działa z każdym głośnikiem JBL, gdy źródłem dźwięku jest komputer (nie telefon). "
            + "Głośnik pozostaje włączony i zużywa baterię, dopóki nie wyłączysz tej opcji.")));

        page.Children.Add(Header(L10n.T("Connection", "Połączenie")));
        page.Children.Add(Card(Toggle(L10n.T("Connect automatically", "Łącz automatycznie"),
            prefs.AutoConnect
                ? L10n.T("Reconnects to your speaker whenever it's nearby.", "Ponownie łączy z głośnikiem, gdy jest w pobliżu.")
                : L10n.T("Pick a speaker in the list to connect.", "Wybierz głośnik z listy, aby połączyć."),
            prefs.AutoConnect, on => prefs.AutoConnect = on)));
        var forget = new Button { Content = L10n.T("Forget…", "Zapomnij…"), IsEnabled = speaker.ActiveAddress is not null };
        forget.Click += async (_, _) => await ConfirmForgetAsync();
        page.Children.Add(Card(Row(L10n.T("Forget this speaker", "Zapomnij ten głośnik"),
            L10n.T("Disconnect and stop reconnecting to it.", "Rozłącz i przestań automatycznie łączyć."), forget)));

        page.Children.Add(Header("Equalizer"));
        page.Children.Add(Card(Toggle(L10n.T("Allow experimental EQ", "Zezwól na eksperymentalny EQ"),
            L10n.T("Lets EQ changes through on models not yet confirmed on real hardware.",
                   "Pozwala zmieniać EQ na modelach jeszcze niepotwierdzonych sprzętowo."),
            speaker.AllowExperimentalWrites, on => speaker.AllowExperimentalWrites = on)));
        if (speaker.Model is { Support: not SupportLevel.Verified } model)
            page.Children.Add(Note(L10n.T($"{model.Name} is {model.Support.Label().ToLowerInvariant()}. A device report helps get it verified.",
                                          $"{model.Name} ma status {model.Support.Label().ToLowerInvariant()}. Raport diagnostyczny pomoże w weryfikacji.")));

        page.Children.Add(Header(L10n.T("General", "Ogólne")));
        page.Children.Add(Card(Toggle(L10n.T("Launch at login", "Uruchamiaj przy starcie"),
            L10n.T("Start JBLControl in the system tray when you sign in to Windows.",
                   "Uruchamiaj JBLControl w zasobniku systemowym po zalogowaniu do Windows."),
            LoginItem.IsEnabled, on =>
            {
                loginError = LoginItem.Set(on);
                rebuild();
            })));
        if (loginError is { } error) page.Children.Add(Note(error, red: true));
        var langBox = new ComboBox
        {
            ItemsSource = new[] { "English", "Polski" },
            SelectedIndex = L10n.IsPolish ? 1 : 0,
            MinWidth = 120,
        };
        langBox.SelectionChanged += (_, _) =>
        {
            prefs.Language = langBox.SelectedIndex == 1 ? "pl" : "en";
            rebuild();
        };
        page.Children.Add(Card(Row(L10n.T("Language", "Język"),
            L10n.T("Choose the interface language.", "Wybierz język interfejsu."), langBox)));
        page.Children.Add(Card(Toggle(L10n.T("Low battery alert", "Alert niskiego poziomu baterii"),
            L10n.T($"Notify when the speaker drops to {Notifier.LowBatteryThreshold}%.",
                   $"Powiadamiaj, gdy bateria spadnie do {Notifier.LowBatteryThreshold}%."),
            prefs.LowBatteryAlert, on => prefs.LowBatteryAlert = on)));

        page.Children.Add(Header(L10n.T("Updates", "Aktualizacje")));
        var updates = UpdateChecker.Shared;
        string status = updates.State switch
        {
            UpdateState.Checking => L10n.T("Checking…", "Sprawdzanie…"),
            UpdateState.UpToDate => L10n.T("You're on the latest version.", "Masz najnowszą wersję."),
            UpdateState.Available => L10n.T($"Version {updates.AvailableVersion} is available.", $"Dostępna jest wersja {updates.AvailableVersion}."),
            UpdateState.Failed => L10n.T("Couldn't reach GitHub.", "Nie udało się połączyć z GitHubem."),
            _ => L10n.T("Updates are published on GitHub.", "Aktualizacje są publikowane na GitHubie."),
        };
        var check = new Button { Content = L10n.T("Check Now", "Sprawdź teraz"), IsEnabled = updates.State != UpdateState.Checking };
        check.Click += async (_, _) => await updates.CheckAsync(userInitiated: true);
        var card = new StackPanel { Spacing = 8 };
        card.Children.Add(Row($"{AppInfo.Name} {AppInfo.Version}", status, check));
        if (updates.State == UpdateState.Available && updates.AvailableUrl is { } url)
            card.Children.Add(new HyperlinkButton { Content = L10n.T("Download from GitHub", "Pobierz z GitHuba"), NavigateUri = new Uri(url), Padding = new Thickness(0) });
        page.Children.Add(Card(card));
        page.Children.Add(Card(Toggle(L10n.T("Check for updates automatically", "Sprawdzaj aktualizacje automatycznie"),
            L10n.T("Once a day, from GitHub Releases.", "Raz dziennie z GitHub Releases."), prefs.AutoCheckUpdates,
            on => prefs.AutoCheckUpdates = on)));
    }

    private async Task ConfirmForgetAsync()
    {
        if (xamlRoot() is not { } root) return;
        var dialog = new ContentDialog
        {
            XamlRoot = root,
            Title = L10n.T($"Forget {speaker.Name ?? "this speaker"}?", $"Zapomnieć {speaker.Name ?? "ten głośnik"}?"),
            Content = L10n.T("JBLControl will disconnect and won't reconnect to it automatically.",
                             "JBLControl rozłączy się i nie będzie łączyć się automatycznie."),
            PrimaryButtonText = L10n.T("Forget Speaker", "Zapomnij głośnik"),
            CloseButtonText = L10n.T("Cancel", "Anuluj"),
            DefaultButton = ContentDialogButton.Close,
        };
        if (await dialog.ShowAsync() == ContentDialogResult.Primary) speaker.ForgetSpeaker();
    }

    // MARK: About

    public void BuildAbout(Panel page)
    {
        var about = new StackPanel { Spacing = 18, Padding = new Thickness(8, 28, 8, 8), HorizontalAlignment = HorizontalAlignment.Stretch };

        var head = new StackPanel { Spacing = 6, HorizontalAlignment = HorizontalAlignment.Center };
        head.Children.Add(new Image { Source = new BitmapImage(new Uri(AppInfo.IconPngPath)), Width = 96, Height = 96 });
        head.Children.Add(new TextBlock { Text = AppInfo.Name, Style = (Style)Application.Current.Resources["SubtitleTextBlockStyle"], HorizontalAlignment = HorizontalAlignment.Center });
        var version = Secondary(L10n.T($"Version {AppInfo.DisplayVersion}", $"Wersja {AppInfo.DisplayVersion}"));
        version.HorizontalAlignment = HorizontalAlignment.Center;
        head.Children.Add(version);
        head.Children.Add(new TextBlock { Text = AppInfo.Tagline, HorizontalAlignment = HorizontalAlignment.Center });
        about.Children.Add(head);

        var buttons = new StackPanel { Orientation = Orientation.Horizontal, Spacing = 10, HorizontalAlignment = HorizontalAlignment.Center };
        buttons.Children.Add(IconButton("", "GitHub", () => AppInfo.Open(AppInfo.RepositoryUrl)));
        buttons.Children.Add(IconButton("", L10n.T("Report an Issue", "Zgłoś problem"), () => AppInfo.Open(AppInfo.IssuesUrl)));
        buttons.Children.Add(IconButton(copied ? "" : "", copied ? L10n.T("Copied", "Skopiowano") : L10n.T("Copy Diagnostics", "Kopiuj diagnostykę"), async () =>
        {
            await Diagnostics.CopyReportAsync(speaker);
            copied = true;
            rebuild();
            await Task.Delay(TimeSpan.FromSeconds(2));
            copied = false;
            rebuild();
        }));
        about.Children.Add(buttons);

        var credits = new RichTextBlock { TextAlignment = TextAlignment.Center, HorizontalAlignment = HorizontalAlignment.Center, FontSize = 12 };
        credits.Foreground = (Brush)Application.Current.Resources["TextFillColorSecondaryBrush"];
        var p = new Paragraph();
        p.Inlines.Add(new Run { Text = L10n.T("Built on protocol research by ", "Oparte na analizie protokołu przez ") });
        p.Inlines.Add(Link("openjbl", "https://github.com/NiceDayZc/openjbl"));
        p.Inlines.Add(new Run { Text = L10n.T(" and ", " oraz ") });
        p.Inlines.Add(Link("jbl-charge5", "https://github.com/hudsonbrendon/jbl-charge5"));
        p.Inlines.Add(new Run { Text = "." });
        p.Inlines.Add(new LineBreak());
        p.Inlines.Add(new Run { Text = L10n.T("Unofficial. Not affiliated with or endorsed by JBL or Harman International.",
                                              "Aplikacja nieoficjalna. Nie jest powiązana z JBL ani Harman International.") });
        credits.Blocks.Add(p);
        about.Children.Add(credits);

        page.Children.Add(about);
    }

    private static Hyperlink Link(string text, string url)
    {
        var link = new Hyperlink { NavigateUri = new Uri(url) };
        link.Inlines.Add(new Run { Text = text });
        return link;
    }

    // MARK: Building blocks (Form / Section / Toggle in SwiftUI)

    public static TextBlock Title(string text) => new()
    {
        Text = text,
        Style = (Style)Application.Current.Resources["TitleTextBlockStyle"],
        Margin = new Thickness(2, 0, 0, 6),
    };

    public static TextBlock Header(string text) => new()
    {
        Text = text,
        Style = (Style)Application.Current.Resources["BodyStrongTextBlockStyle"],
        Margin = new Thickness(2, 14, 0, 2),
    };

    public static Border Card(UIElement content) => new()
    {
        Style = (Style)Application.Current.Resources["CardStyle"],
        Padding = new Thickness(16, 12, 16, 12),
        Child = content,
    };

    public static TextBlock Secondary(string text) => new()
    {
        Text = text,
        Style = (Style)Application.Current.Resources["CaptionTextBlockStyle"],
        Foreground = (Brush)Application.Current.Resources["TextFillColorSecondaryBrush"],
        TextWrapping = TextWrapping.Wrap,
    };

    private static TextBlock Note(string text, bool red = false, bool orange = false)
    {
        var note = Secondary(text);
        note.Margin = new Thickness(4, 2, 4, 0);
        if (red) note.Foreground = new SolidColorBrush(Microsoft.UI.Colors.Red);
        if (orange) note.Foreground = new SolidColorBrush(global::Windows.UI.Color.FromArgb(0xFF, 0xE0, 0x7A, 0x00));
        return note;
    }

    public static Grid Row(string title, string detail, FrameworkElement control)
    {
        var grid = new Grid { ColumnSpacing = 16 };
        grid.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
        grid.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
        var text = new StackPanel { Spacing = 2, VerticalAlignment = VerticalAlignment.Center };
        text.Children.Add(new TextBlock { Text = title, TextWrapping = TextWrapping.Wrap });
        text.Children.Add(Secondary(detail));
        grid.Children.Add(text);
        control.VerticalAlignment = VerticalAlignment.Center;
        Grid.SetColumn(control, 1);
        grid.Children.Add(control);
        return grid;
    }

    public static Grid Toggle(string title, string detail, bool isOn, Action<bool> changed)
    {
        var toggle = new ToggleSwitch { IsOn = isOn, OnContent = "", OffContent = "", MinWidth = 0 };
        // The visible label is a separate text block; give the switch the same name for screen readers.
        Microsoft.UI.Xaml.Automation.AutomationProperties.SetName(toggle, title);
        toggle.Toggled += (_, _) =>
        {
            if (toggle.IsOn != isOn) changed(toggle.IsOn);
        };
        return Row(title, detail, toggle);
    }

    public static Button IconButton(string glyph, string text, Action click)
    {
        var content = new StackPanel { Orientation = Orientation.Horizontal, Spacing = 8 };
        content.Children.Add(new FontIcon { Glyph = glyph, FontSize = 14 });
        content.Children.Add(new TextBlock { Text = text });
        var button = new Button { Content = content };
        button.Click += (_, _) => click();
        return button;
    }
}
