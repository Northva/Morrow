using System;
using System.Diagnostics;
using System.Drawing;
using System.IO;
using System.Net;
using System.Net.Sockets;
using System.Runtime.InteropServices;
using System.Threading;
using System.Threading.Tasks;
using System.Windows.Forms;
#if WEBVIEW2
using Microsoft.Web.WebView2.Core;
using Microsoft.Web.WebView2.WinForms;
#endif

// Moonlight.exe : une vraie fenêtre d'application.
//  - démarre le moteur (app\Moonlight.ps1) sans fenêtre console
//  - affiche l'interface dans sa propre fenêtre (WebView2, intégré à Windows 10/11)
//  - si WebView2 n'est pas disponible : repli sur une fenêtre Edge en mode application
static class Program
{
    const int PortMin = 47831, PortMax = 47845;

    [DllImport("user32.dll")] static extern bool SetProcessDPIAware();
    [DllImport("kernel32.dll", CharSet = CharSet.Unicode)] static extern bool SetDllDirectory(string chemin);

    static int PortLibre()
    {
        for (int p = PortMin; p <= PortMax; p++)
        {
            try { var l = new TcpListener(IPAddress.Loopback, p); l.Start(); l.Stop(); return p; }
            catch (SocketException) { }
        }
        return 0;
    }

    [STAThread]
    static void Main()
    {
        bool premier;
        using (var mutex = new Mutex(true, "Moonlight.Launcher.SingleInstance", out premier))
        {
            if (!premier) return; // déjà ouvert : on ne lance pas une 2e copie

            try { SetProcessDPIAware(); } catch { }
            Application.EnableVisualStyles();
            Application.SetCompatibleTextRenderingDefault(false);

            string dossier = AppDomain.CurrentDomain.BaseDirectory;
            string script = Path.Combine(dossier, "app", "Moonlight.ps1");
            string ps = Path.Combine(Environment.SystemDirectory, @"WindowsPowerShell\v1.0\powershell.exe");

            if (!File.Exists(script))
            {
                MessageBox.Show("Fichier introuvable :\n" + script + "\n\nLe dossier \"app\" doit rester à côté de Moonlight.exe.",
                    "Moonlight", MessageBoxButtons.OK, MessageBoxIcon.Error);
                return;
            }
            if (!File.Exists(ps)) ps = "powershell.exe";

            int port = PortLibre();
            if (port == 0)
            {
                MessageBox.Show("Aucun port libre pour le serveur local de Moonlight (" + PortMin + "-" + PortMax + ").",
                    "Moonlight", MessageBoxButtons.OK, MessageBoxIcon.Error);
                return;
            }

            // Bibliothèque native de WebView2 (dossier x64 ou x86 à côté de Moonlight.exe)
            try { SetDllDirectory(Path.Combine(dossier, IntPtr.Size == 8 ? "x64" : "x86")); } catch { }

            var psi = new ProcessStartInfo(ps,
                "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File \"" + script + "\" -LocalPort " + port + " -NoBrowser -ParentPid " + Process.GetCurrentProcess().Id);
            psi.UseShellExecute = false;
            psi.CreateNoWindow = true;
            psi.WorkingDirectory = dossier;

            Process moteur;
            try { moteur = Process.Start(psi); }
            catch (Exception e)
            {
                MessageBox.Show("Impossible de démarrer Moonlight :\n" + e.Message,
                    "Moonlight", MessageBoxButtons.OK, MessageBoxIcon.Error);
                return;
            }

            Application.Run(new FenetreMoonlight(moteur, port));
        }
    }
}

class FenetreMoonlight : Form
{
    readonly Process moteur;
    readonly int port;
    readonly string url;
    bool fermeture;
    readonly Label attente;
#if WEBVIEW2
    WebView2 web;
#endif

    public FenetreMoonlight(Process moteur, int port)
    {
        this.moteur = moteur;
        this.port = port;
        this.url = "http://127.0.0.1:" + port + "/";

        Text = "Moonlight";
        ClientSize = new Size(1280, 800);
        MinimumSize = new Size(900, 600);
        StartPosition = FormStartPosition.CenterScreen;
        BackColor = Color.White;
        try { Icon = Icon.ExtractAssociatedIcon(Application.ExecutablePath); } catch { }

        attente = new Label();
        attente.Text = "Démarrage de Moonlight…";
        attente.Dock = DockStyle.Fill;
        attente.TextAlign = ContentAlignment.MiddleCenter;
        attente.Font = new Font("Segoe UI", 14f);
        attente.ForeColor = Color.FromArgb(90, 90, 90);
        Controls.Add(attente);

        // Si le moteur s'arrête (plantage ou fermeture), la fenêtre se ferme aussi
        moteur.EnableRaisingEvents = true;
        moteur.Exited += (s, e) =>
        {
            if (fermeture) return;
            try { BeginInvoke(new Action(Close)); } catch { }
        };

        Shown += async (s, e) => await Demarrer();
        FormClosing += (s, e) => { fermeture = true; };
        FormClosed += (s, e) => Arreter();
    }

    async Task Demarrer()
    {
        bool pret = await Task.Run(() => AttendreServeur());
        if (!pret)
        {
            if (fermeture) return;
            MessageBox.Show("Le moteur de Moonlight n'a pas démarré.\n\nEssaie « Lancer_Moonlight.bat » pour voir si PowerShell est bloqué sur ce PC.",
                "Moonlight", MessageBoxButtons.OK, MessageBoxIcon.Error);
            Close();
            return;
        }
        bool integre = false;
#if WEBVIEW2
        integre = await OuvrirWebView();
#endif
        if (!integre) OuvrirEdge();
    }

    bool AttendreServeur()
    {
        var fin = DateTime.UtcNow.AddSeconds(60);
        while (DateTime.UtcNow < fin)
        {
            if (fermeture || moteur.HasExited) return false;
            try { using (var c = new TcpClient()) { c.Connect("127.0.0.1", port); return true; } }
            catch { }
            Thread.Sleep(200);
        }
        return false;
    }

#if WEBVIEW2
    async Task<bool> OuvrirWebView()
    {
        try
        {
            string version = CoreWebView2Environment.GetAvailableBrowserVersionString();
            if (string.IsNullOrEmpty(version)) return false;

            string profil = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "Moonlight", "webview2");
            Directory.CreateDirectory(profil);
            var env = await CoreWebView2Environment.CreateAsync(null, profil);

            web = new WebView2();
            web.Dock = DockStyle.Fill;
            Controls.Add(web);
            await web.EnsureCoreWebView2Async(env);

            var cw = web.CoreWebView2;
            cw.Settings.IsStatusBarEnabled = false;
            cw.Settings.IsZoomControlEnabled = false;
            // Les liens externes (page de connexion Microsoft...) s'ouvrent dans le navigateur par défaut
            cw.NewWindowRequested += (s, e) => { e.Handled = true; OuvrirExterne(e.Uri); };
            cw.NavigationStarting += (s, e) =>
            {
                if (!e.Uri.StartsWith(url, StringComparison.OrdinalIgnoreCase) && !e.Uri.StartsWith("about:", StringComparison.OrdinalIgnoreCase))
                { e.Cancel = true; OuvrirExterne(e.Uri); }
            };
            cw.Navigate(url);
            web.BringToFront();
            return true;
        }
        catch (Exception)
        {
            if (web != null) { try { Controls.Remove(web); web.Dispose(); } catch { } web = null; }
            return false;
        }
    }
#endif

    static void OuvrirExterne(string uri)
    {
        if (uri == null) return;
        if (!uri.StartsWith("http://", StringComparison.OrdinalIgnoreCase) && !uri.StartsWith("https://", StringComparison.OrdinalIgnoreCase)) return;
        try { Process.Start(uri); } catch { }
    }

    // Repli : fenêtre Edge en mode application (le moteur se ferme tout seul quand elle est fermée)
    void OuvrirEdge()
    {
        string profil = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "Moonlight", "edge-profile");
        try { Process.Start("msedge.exe", "--app=" + url + " --user-data-dir=\"" + profil + "\" --start-maximized --no-first-run --disable-background-timer-throttling --disable-renderer-backgrounding --disable-backgrounding-occluded-windows"); }
        catch { try { Process.Start(url); } catch { } }
        ShowInTaskbar = false;
        Hide();
    }

    void Arreter()
    {
        fermeture = true;
#if WEBVIEW2
        try { if (web != null) web.Dispose(); } catch { }
#endif
        try { if (!moteur.HasExited) moteur.Kill(); } catch { }
    }
}
