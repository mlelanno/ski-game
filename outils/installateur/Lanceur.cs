// Lance Grand Domaine sans fenêtre de console, après avoir vérifié que Windows sait parler Vulkan à une carte.
// Compilé par paquet.ps1 avec le compilateur C# fourni par Windows (.NET Framework 4).
// Essai de la fenêtre d'erreur : GrandDomaine-Lanceur.exe --sans-vulkan
using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Drawing;
using System.Globalization;
using System.IO;
using System.Management;
using System.Reflection;
using System.Runtime.InteropServices;
using System.Text;
using System.Text.RegularExpressions;
using System.Windows.Forms;

[assembly: AssemblyTitle("Grand Domaine")]
[assembly: AssemblyProduct("Grand Domaine")]

/// Langue choisie dans le jeu, sinon celle de Windows, sinon l'anglais.
static class Mots
{
    static readonly string[] Codes = { "fr", "en", "es", "de", "it", "ru", "zh" };
    static readonly Dictionary<string, string[]> Textes = new Dictionary<string, string[]> {
        { "introuvable", new[] { "GrandDomaine.exe est introuvable.\nRéinstalle le jeu : ta partie sera gardée.", "GrandDomaine.exe is missing.\nReinstall the game: your progress will be kept.", "Falta GrandDomaine.exe.\nVuelve a instalar el juego: tu partida se conservará.", "GrandDomaine.exe fehlt.\nInstalliere das Spiel neu: Dein Spielstand bleibt erhalten.", "GrandDomaine.exe non si trova.\nReinstalla il gioco: la tua partita sarà conservata.", "Файл GrandDomaine.exe не найден.\nПереустанови игру: сохранение останется.", "找不到 GrandDomaine.exe。\n请重新安装游戏，你的存档会保留。" } },
        { "rate", new[] { "Le jeu n'a pas pu démarrer.", "The game could not start.", "El juego no ha podido arrancar.", "Das Spiel konnte nicht starten.", "Il gioco non si è avviato.", "Не удалось запустить игру.", "游戏无法启动。" } },
        { "titre", new[] { "Ta carte graphique ne répond pas", "Your graphics card is not responding", "Tu tarjeta gráfica no responde", "Deine Grafikkarte antwortet nicht", "La scheda grafica non risponde", "Видеокарта не отвечает", "显卡没有响应" } },
        { "vulkan", new[] { "Le jeu a besoin de Vulkan, fourni par le pilote de la carte graphique. Windows n'a trouvé aucune carte compatible. Le plus souvent, mettre le pilote à jour suffit.", "The game needs Vulkan, which comes with the graphics driver. Windows found no compatible card. Updating the driver usually fixes this.", "El juego necesita Vulkan, incluido en el controlador de la tarjeta gráfica. Windows no ha encontrado ninguna tarjeta compatible. Casi siempre basta con actualizar el controlador.", "Das Spiel braucht Vulkan, das mit dem Grafiktreiber kommt. Windows hat keine passende Karte gefunden. Meist genügt es, den Treiber zu aktualisieren.", "Il gioco ha bisogno di Vulkan, fornito dal driver della scheda grafica. Windows non ha trovato nessuna scheda compatibile. Di solito basta aggiornare il driver.", "Игре нужен Vulkan, он входит в драйвер видеокарты. Windows не нашла подходящей видеокарты. Чаще всего достаточно обновить драйвер.", "游戏需要显卡驱动自带的 Vulkan。Windows 没有找到兼容的显卡。通常更新驱动即可解决。" } },
        { "carte", new[] { "Carte trouvée : ", "Card found: ", "Tarjeta encontrada: ", "Gefundene Karte: ", "Scheda trovata: ", "Найдена видеокарта: ", "检测到的显卡：" } },
        { "inconnue", new[] { "inconnue", "unknown", "desconocida", "unbekannt", "sconosciuta", "неизвестна", "未知" } },
        { "pages", new[] { "Pages officielles des pilotes :", "Official driver pages:", "Páginas oficiales de los controladores:", "Offizielle Treiberseiten:", "Pagine ufficiali dei driver:", "Официальные страницы драйверов:", "官方驱动页面：" } },
        { "apres", new[] { "Après l'installation du pilote, redémarre le PC puis relance le jeu. Une carte d'avant 2013 environ peut ne jamais convenir.", "After installing the driver, restart the PC and launch the game again. Cards from before about 2013 may never work.", "Después de instalar el controlador, reinicia el PC y vuelve a abrir el juego. Una tarjeta anterior a 2013, más o menos, puede no servir nunca.", "Starte nach der Installation den PC neu und öffne das Spiel noch einmal. Karten von vor etwa 2013 sind möglicherweise nie geeignet.", "Dopo aver installato il driver, riavvia il PC e rilancia il gioco. Una scheda precedente al 2013 circa potrebbe non andare mai bene.", "После установки драйвера перезагрузи компьютер и снова запусти игру. Видеокарты старше примерно 2013 года могут не подойти.", "安装驱动后，请重启电脑再运行游戏。大约 2013 年以前的显卡可能无法使用。" } },
        { "essayer", new[] { "Essayer quand même", "Try anyway", "Probar de todos modos", "Trotzdem versuchen", "Prova comunque", "Всё равно запустить", "仍然尝试" } },
        { "fermer", new[] { "Fermer", "Close", "Cerrar", "Schließen", "Chiudi", "Закрыть", "关闭" } },
        { "navigateur", new[] { "Ouvre cette page dans ton navigateur :", "Open this page in your browser:", "Abre esta página en tu navegador:", "Öffne diese Seite in deinem Browser:", "Apri questa pagina nel browser:", "Открой эту страницу в браузере:", "请在浏览器中打开此页面：" } },
    };
    static readonly int Langue = Choisir();

    /// Segoe UI n'a pas les caractères chinois, et Windows les mélange alors de plusieurs polices.
    public static string Police { get { return Langue == 6 ? "Microsoft YaHei UI" : "Segoe UI"; } }
    public static string Gras { get { return Langue == 6 ? "" : " Semibold"; } }
    public static bool Francais { get { return Langue == 0; } }
    public static string Dire(string cle) { return Textes[cle][Langue]; }

    static int Choisir()
    {
        string code = CultureInfo.CurrentUICulture.TwoLetterISOLanguageName;
        try
        {
            string partie = Path.Combine(AppDomain.CurrentDomain.BaseDirectory, "sauvegarde", "sauvegarde.json");
            Match m = Regex.Match(File.Exists(partie) ? File.ReadAllText(partie) : "", "\"langue\"\\s*:\\s*\"([a-z]{2})\"");
            if (m.Success) code = m.Groups[1].Value;
        }
        catch (Exception e) { if (!(e is IOException || e is UnauthorizedAccessException)) throw; }
        int i = Array.IndexOf(Codes, code);
        return i < 0 ? 1 : i;
    }
}

static class Lanceur
{
    [DllImport("kernel32", CharSet = CharSet.Unicode)] static extern IntPtr LoadLibraryEx(string nom, IntPtr zero, uint options);
    [DllImport("kernel32", CharSet = CharSet.Ansi)] static extern IntPtr GetProcAddress(IntPtr dll, string nom);
    [DllImport("user32")] static extern bool SetProcessDPIAware();

    [StructLayout(LayoutKind.Sequential)]
    struct Creation { public int type; public IntPtr suite; public uint options; public IntPtr appli; public uint couches; public IntPtr nomsCouches; public uint extensions; public IntPtr nomsExtensions; }
    delegate int CreateInstance(ref Creation c, IntPtr alloc, out IntPtr instance);
    delegate int EnumerateDevices(IntPtr instance, ref uint nombre, IntPtr liste);
    delegate void DestroyInstance(IntPtr instance, IntPtr alloc);

    static T Fonction<T>(IntPtr dll, string nom) where T : class
    {
        IntPtr p = GetProcAddress(dll, nom);
        return p == IntPtr.Zero ? null : (T)(object)Marshal.GetDelegateForFunctionPointer(p, typeof(T));
    }

    static bool VulkanMarche()
    {
        IntPtr dll = LoadLibraryEx("vulkan-1.dll", IntPtr.Zero, 0x800);   // dossier système seulement
        if (dll == IntPtr.Zero) return false;
        var creer = Fonction<CreateInstance>(dll, "vkCreateInstance");
        var lister = Fonction<EnumerateDevices>(dll, "vkEnumeratePhysicalDevices");
        var detruire = Fonction<DestroyInstance>(dll, "vkDestroyInstance");
        if (creer == null || lister == null || detruire == null) return false;
        var c = new Creation { type = 1 };
        IntPtr instance;
        if (creer(ref c, IntPtr.Zero, out instance) != 0) return false;
        uint nombre = 0;
        bool ok = lister(instance, ref nombre, IntPtr.Zero) == 0 && nombre > 0;
        detruire(instance, IntPtr.Zero);
        return ok;
    }

    static string Citer(string a)
    {
        return a.Length > 0 && a.IndexOfAny(new[] { ' ', '\t', '"' }) < 0 ? a : "\"" + a.Replace("\"", "\\\"") + "\"";
    }

    static int Jouer(string dossier, List<string> arguments)
    {
        string exe = Path.Combine(dossier, "GrandDomaine.exe");
        if (!File.Exists(exe))
        {
            MessageBox.Show(Mots.Dire("introuvable"), "Grand Domaine", MessageBoxButtons.OK, MessageBoxIcon.Error);
            return 1;
        }
        var p = new ProcessStartInfo(exe, string.Join(" ", arguments.ConvertAll(Citer).ToArray())) { WorkingDirectory = dossier, UseShellExecute = false };
        try      // tout reste dans le dossier du jeu, rien dans AppData
        {
            string cache = Path.Combine(dossier, "sauvegarde", "cache");
            Directory.CreateDirectory(cache);
            foreach (string v in new[] { "APPDATA", "LOCALAPPDATA", "TEMP", "TMP" }) p.EnvironmentVariables[v] = cache;
        }
        catch (Exception e) { if (!(e is IOException || e is UnauthorizedAccessException)) throw; }
        Process.Start(p);
        return 0;
    }

    [STAThread]
    static int Main(string[] args)
    {
        string dossier = AppDomain.CurrentDomain.BaseDirectory;
        var arguments = new List<string>(args);
        bool simule = arguments.Remove("--sans-vulkan");
        try
        {
            if (!simule && VulkanMarche()) return Jouer(dossier, arguments);
            SetProcessDPIAware();
            Application.EnableVisualStyles();
            if (new Avis().ShowDialog() == DialogResult.Retry) return Jouer(dossier, arguments);
            return 2;
        }
        catch (Exception e)
        {
            MessageBox.Show(Mots.Dire("rate") + "\n\n" + e.Message, "Grand Domaine", MessageBoxButtons.OK, MessageBoxIcon.Error);
            return 1;
        }
    }
}

class Avis : Form
{
    static readonly Color Papier = Color.FromArgb(246, 241, 230), Encre = Color.FromArgb(36, 48, 66), Vermillon = Color.FromArgb(214, 72, 44);
    static readonly string[][] Marques = {
        new[] { "NVIDIA", Mots.Francais ? "https://www.nvidia.com/fr-fr/drivers/" : "https://www.nvidia.com/en-us/drivers/" },
        new[] { "AMD", Mots.Francais ? "https://www.amd.com/fr/support/download/drivers.html" : "https://www.amd.com/en/support/download/drivers.html" },
        new[] { "Intel", Mots.Francais ? "https://www.intel.fr/content/www/fr/fr/support/detect.html" : "https://www.intel.com/content/www/us/en/support/detect.html" } };

    public Avis()
    {
        Text = "Grand Domaine";
        Icon = Icon.ExtractAssociatedIcon(Application.ExecutablePath);
        AutoScaleDimensions = new SizeF(96, 96);
        AutoScaleMode = AutoScaleMode.Dpi;
        ClientSize = new Size(560, 378);
        FormBorderStyle = FormBorderStyle.FixedDialog;
        MaximizeBox = MinimizeBox = false;
        StartPosition = FormStartPosition.CenterScreen;
        BackColor = Papier;
        ForeColor = Encre;
        Font = new Font(Mots.Police, 10f);

        string cartes = Cartes();
        Texte(Mots.Dire("titre"), 24, 20, 512, 34, new Font(Mots.Police + Mots.Gras, 15f), Encre);
        Texte(Mots.Dire("vulkan"), 24, 62, 512, 66, Font, Encre);
        Texte(Mots.Dire("carte") + (cartes == "" ? Mots.Dire("inconnue") : cartes), 24, 132, 512, 42, new Font(Mots.Police + Mots.Gras, 10f), Encre);
        Texte(Mots.Dire("pages"), 24, 178, 512, 22, Font, Encre);
        for (int i = 0; i < 3; i++)
        {
            string adresse = Marques[i][1];
            bool sienne = cartes.IndexOf(Marques[i][0], StringComparison.OrdinalIgnoreCase) >= 0 || (i == 1 && cartes.Contains("Radeon"));
            Bouton(Marques[i][0], 24 + i * 174, 206, 164, sienne).Click += delegate { Ouvrir(adresse); };
        }
        Texte(Mots.Dire("apres"),
            24, 254, 512, 66, Font, Encre);
        Bouton(Mots.Dire("essayer"), 24, 328, 190, false).DialogResult = DialogResult.Retry;
        Button fermer = Bouton(Mots.Dire("fermer"), 416, 328, 120, false);
        fermer.DialogResult = DialogResult.Cancel;
        CancelButton = fermer;
        ActiveControl = fermer;
        AcceptButton = fermer;
    }

    static string Cartes()
    {
        var noms = new List<string>();
        try
        {
            foreach (ManagementObject o in new ManagementObjectSearcher("SELECT Name FROM Win32_VideoController").Get()) noms.Add("" + o["Name"]);
        }
        catch (Exception e) { if (!(e is ManagementException || e is COMException || e is UnauthorizedAccessException)) throw; }
        return string.Join(", ", noms.ToArray());
    }

    static void Ouvrir(string adresse)
    {
        try { Process.Start(new ProcessStartInfo(adresse) { UseShellExecute = true }); }
        catch (System.ComponentModel.Win32Exception) { MessageBox.Show(Mots.Dire("navigateur") + "\n" + adresse, "Grand Domaine"); }
    }

    void Texte(string t, int x, int y, int l, int h, Font f, Color c)
    {
        Controls.Add(new Label { Text = t, Left = x, Top = y, Width = l, Height = h, Font = f, ForeColor = c });
    }

    Button Bouton(string t, int x, int y, int l, bool fort)
    {
        var b = new Button { Text = t, Left = x, Top = y, Width = l, Height = 34, FlatStyle = FlatStyle.Flat, BackColor = fort ? Vermillon : Color.White, ForeColor = fort ? Color.White : Encre };
        b.FlatAppearance.BorderColor = fort ? Vermillon : Encre;
        Controls.Add(b);
        return b;
    }
}
