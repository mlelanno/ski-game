// Lance Grand Domaine sans fenêtre de console, après avoir vérifié que Windows sait parler Vulkan à une carte.
// Compilé par paquet.ps1 avec le compilateur C# fourni par Windows (.NET Framework 4).
// Essai de la fenêtre d'erreur : GrandDomaine-Lanceur.exe --sans-vulkan
using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Drawing;
using System.IO;
using System.Management;
using System.Reflection;
using System.Runtime.InteropServices;
using System.Text;
using System.Windows.Forms;

[assembly: AssemblyTitle("Grand Domaine")]
[assembly: AssemblyProduct("Grand Domaine")]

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
            MessageBox.Show("GrandDomaine.exe est introuvable.\nRéinstalle le jeu : ta partie sera gardée.", "Grand Domaine", MessageBoxButtons.OK, MessageBoxIcon.Error);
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
            MessageBox.Show("Le jeu n'a pas pu démarrer.\n\n" + e.Message, "Grand Domaine", MessageBoxButtons.OK, MessageBoxIcon.Error);
            return 1;
        }
    }
}

class Avis : Form
{
    static readonly Color Papier = Color.FromArgb(246, 241, 230), Encre = Color.FromArgb(36, 48, 66), Vermillon = Color.FromArgb(214, 72, 44);
    static readonly string[][] Marques = {
        new[] { "NVIDIA", "https://www.nvidia.com/fr-fr/drivers/" },
        new[] { "AMD", "https://www.amd.com/fr/support/download/drivers.html" },
        new[] { "Intel", "https://www.intel.fr/content/www/fr/fr/support/detect.html" } };

    public Avis()
    {
        Text = "Grand Domaine";
        Icon = Icon.ExtractAssociatedIcon(Application.ExecutablePath);
        AutoScaleDimensions = new SizeF(96, 96);
        AutoScaleMode = AutoScaleMode.Dpi;
        ClientSize = new Size(560, 356);
        FormBorderStyle = FormBorderStyle.FixedDialog;
        MaximizeBox = MinimizeBox = false;
        StartPosition = FormStartPosition.CenterScreen;
        BackColor = Papier;
        ForeColor = Encre;
        Font = new Font("Segoe UI", 10f);

        string cartes = Cartes();
        Texte("Ta carte graphique ne répond pas", 24, 20, 512, 34, new Font("Segoe UI Semibold", 15f), Encre);
        Texte("Le jeu a besoin de Vulkan, fourni par le pilote de la carte graphique. Windows n'a trouvé aucune carte compatible. "
            + "Le plus souvent, mettre le pilote à jour suffit.", 24, 62, 512, 66, Font, Encre);
        Texte("Carte trouvée : " + (cartes == "" ? "inconnue" : cartes), 24, 132, 512, 42, new Font("Segoe UI Semibold", 10f), Encre);
        Texte("Pages officielles des pilotes :", 24, 178, 512, 22, Font, Encre);
        for (int i = 0; i < 3; i++)
        {
            string adresse = Marques[i][1];
            bool sienne = cartes.IndexOf(Marques[i][0], StringComparison.OrdinalIgnoreCase) >= 0 || (i == 1 && cartes.Contains("Radeon"));
            Bouton(Marques[i][0], 24 + i * 174, 206, 164, sienne).Click += delegate { Ouvrir(adresse); };
        }
        Texte("Après l'installation du pilote, redémarre le PC puis relance le jeu. Une carte d'avant 2013 environ peut ne jamais convenir.",
            24, 254, 512, 44, Font, Encre);
        Bouton("Essayer quand même", 24, 306, 190, false).DialogResult = DialogResult.Retry;
        Button fermer = Bouton("Fermer", 416, 306, 120, false);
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
        catch (System.ComponentModel.Win32Exception) { MessageBox.Show("Ouvre cette page dans ton navigateur :\n" + adresse, "Grand Domaine"); }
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
