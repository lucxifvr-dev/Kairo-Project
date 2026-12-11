// Guardián de Kairo: servicio de Windows mínimo que siempre está en marcha.
// - Mantiene el servicio de Tailscale encendido.
// - Escucha órdenes firmadas del móvil (UDP 8767): abrir Kairo, apagar, reiniciar o suspender la PC.
// Consumo: sin trabajo en reposo (socket bloqueado + una comprobación por minuto), ~10 MB de RAM.
// Compilar (sin instalar nada, usa el .NET Framework que trae Windows):
//   %WINDIR%\Microsoft.NET\Framework64\v4.0.30319\csc.exe /nologo /optimize /target:exe /out:KairoGuard.exe KairoGuard.cs
using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.Net;
using System.Net.Sockets;
using System.Runtime.InteropServices;
using System.Security.AccessControl;
using System.Security.Cryptography;
using System.Security.Principal;
using System.ServiceProcess;
using System.Text;
using System.Threading;

public class KairoGuard : ServiceBase
{
    public const int Port = 8767;
    static readonly string Dir = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.CommonApplicationData), "Kairo");
    static readonly string KeyFile = Path.Combine(Dir, "guard.key");
    static readonly string LogFile = Path.Combine(Dir, "guard.log");

    UdpClient udp;
    Thread worker;
    Timer tick;
    volatile bool running;
    byte[] secret;
    readonly Dictionary<string, DateTime> nonces = new Dictionary<string, DateTime>();
    readonly List<DateTime> fails = new List<DateTime>();

    public KairoGuard() { ServiceName = "KairoGuard"; CanStop = true; CanShutdown = true; }

    public static void Main(string[] args)
    {
        if (args.Length > 0 && args[0] == "--console")
        {
            var g = new KairoGuard();
            g.OnStart(null);
            Console.WriteLine("Guardián en marcha (consola). Intro para salir.");
            if (Console.IsInputRedirected) Thread.Sleep(Timeout.Infinite); else Console.ReadLine();
            g.OnStop();
            return;
        }
        if (args.Length > 0 && args[0] == "--key") { Console.Write(LoadKey()); return; }
        Run(new KairoGuard());
    }

    protected override void OnStart(string[] args)
    {
        PrepareDir();
        secret = Encoding.ASCII.GetBytes(LoadKey());
        running = true;
        udp = new UdpClient(new IPEndPoint(IPAddress.Any, Port));
        worker = new Thread(Loop) { IsBackground = true, Name = "udp" };
        worker.Start();
        tick = new Timer(_ => EnsureTailscale(), null, 5000, 60000);
        Log("Iniciado");
    }

    protected override void OnStop()
    {
        running = false;
        try { udp.Close(); } catch { }
        if (tick != null) tick.Dispose();
        Log("Detenido");
    }

    // ───────── Carpeta protegida ─────────
    // El servicio corre como SYSTEM: si otro usuario de la PC pudiera preparar la carpeta (enlaces, archivos trampa),
    // lo usaría para escribir donde no debe. Solo SYSTEM y administradores escriben; los usuarios solo leen.
    static FileSystemAccessRule Rule(WellKnownSidType who, FileSystemRights r)
    {
        return new FileSystemAccessRule(new SecurityIdentifier(who, null), r, InheritanceFlags.ContainerInherit | InheritanceFlags.ObjectInherit, PropagationFlags.None, AccessControlType.Allow);
    }

    static bool IsLink(string p) { return (File.GetAttributes(p) & FileAttributes.ReparsePoint) != 0; }

    static void PrepareDir()
    {
        try
        {
            if (Directory.Exists(Dir) && IsLink(Dir)) Directory.Delete(Dir); // quita el enlace, no su destino
            var di = Directory.CreateDirectory(Dir);
            var admins = new SecurityIdentifier(WellKnownSidType.BuiltinAdministratorsSid, null);
            var system = new SecurityIdentifier(WellKnownSidType.LocalSystemSid, null);
            var old = di.GetAccessControl();
            bool safe = old.AreAccessRulesProtected;
            var sec = new DirectorySecurity();
            sec.SetOwner(admins);
            sec.SetAccessRuleProtection(true, false);
            sec.AddAccessRule(Rule(WellKnownSidType.LocalSystemSid, FileSystemRights.FullControl));
            sec.AddAccessRule(Rule(WellKnownSidType.BuiltinAdministratorsSid, FileSystemRights.FullControl));
            sec.AddAccessRule(Rule(WellKnownSidType.BuiltinUsersSid, FileSystemRights.ReadAndExecute));
            di.SetAccessControl(sec);
            if (!safe)
            {
                // Primera vez con la carpeta protegida: fuera lo que hubiera podido dejar otro. La clave se conserva
                // solo si es un archivo normal creado por un administrador o por el propio servicio.
                if (File.Exists(LogFile)) File.Delete(LogFile);
                if (File.Exists(KeyFile))
                {
                    var o = File.GetAccessControl(KeyFile).GetOwner(typeof(SecurityIdentifier));
                    if (IsLink(KeyFile) || !(o.Equals(admins) || o.Equals(system))) File.Delete(KeyFile);
                }
            }
        }
        catch (Exception e) { Log("Carpeta: " + e.Message); }
    }

    // ───────── Clave compartida (32 bytes aleatorios en hex) ─────────
    static string LoadKey()
    {
        Directory.CreateDirectory(Dir);
        if (File.Exists(KeyFile))
        {
            var k = File.ReadAllText(KeyFile).Trim();
            if (k.Length == 64) return k;
        }
        var b = new byte[32];
        using (var r = RandomNumberGenerator.Create()) r.GetBytes(b);
        var hex = BitConverter.ToString(b).Replace("-", "").ToLowerInvariant();
        File.WriteAllText(KeyFile, hex);
        try
        {
            // Solo SYSTEM, administradores y usuarios de esta PC (lectura). Nadie de fuera la ve.
            var sec = new FileSecurity();
            sec.SetAccessRuleProtection(true, false);
            sec.AddAccessRule(new FileSystemAccessRule(new SecurityIdentifier(WellKnownSidType.LocalSystemSid, null), FileSystemRights.FullControl, AccessControlType.Allow));
            sec.AddAccessRule(new FileSystemAccessRule(new SecurityIdentifier(WellKnownSidType.BuiltinAdministratorsSid, null), FileSystemRights.FullControl, AccessControlType.Allow));
            sec.AddAccessRule(new FileSystemAccessRule(new SecurityIdentifier(WellKnownSidType.BuiltinUsersSid, null), FileSystemRights.Read, AccessControlType.Allow));
            File.SetAccessControl(KeyFile, sec);
        }
        catch (Exception e) { Log("ACL: " + e.Message); }
        return hex;
    }

    // ───────── Bucle de órdenes ─────────
    void Loop()
    {
        while (running)
        {
            IPEndPoint from = new IPEndPoint(IPAddress.Any, 0);
            byte[] data;
            try { data = udp.Receive(ref from); }
            catch { if (!running) return; Thread.Sleep(200); continue; }
            if (data.Length > 512 || !Allowed(from.Address)) continue;
            string reply;
            try { reply = Handle(Encoding.ASCII.GetString(data)); }
            catch (Exception e) { reply = "ERR|" + e.Message; }
            if (reply == null) continue;
            try { var r = Encoding.UTF8.GetBytes(reply); udp.Send(r, r.Length, from); } catch { }
        }
    }

    // Solo redes privadas, Tailscale (100.64.0.0/10) y la propia PC.
    static bool Allowed(IPAddress a)
    {
        if (a.AddressFamily != AddressFamily.InterNetwork) return false;
        var b = a.GetAddressBytes();
        return b[0] == 10 || b[0] == 127 || (b[0] == 192 && b[1] == 168) || (b[0] == 172 && b[1] >= 16 && b[1] <= 31) || (b[0] == 100 && b[1] >= 64 && b[1] <= 127);
    }

    // Formato: KG1|orden|marca_ms|nonce|hmac_sha256_hex("KG1|orden|marca_ms|nonce")
    string Handle(string msg)
    {
        var now = DateTime.UtcNow;
        var p = msg.Split('|');
        if (p.Length != 5 || p[0] != "KG1") return null; // ruido de la red: ni se contesta
        long ts;
        if (!long.TryParse(p[2], out ts)) return Fail("formato");
        var age = Math.Abs((now - new DateTime(1970, 1, 1, 0, 0, 0, DateTimeKind.Utc).AddMilliseconds(ts)).TotalSeconds);
        if (age > 90) return Fail("hora no válida (revisa el reloj del móvil)");
        if (p[3].Length < 16 || p[3].Length > 64) return Fail("formato");
        string expect;
        using (var h = new HMACSHA256(secret)) expect = Hex(h.ComputeHash(Encoding.ASCII.GetBytes(string.Join("|", p, 0, 4))));
        if (!SlowEquals(expect, p[4].ToLowerInvariant())) return Fail("firma");
        lock (nonces)
        {
            var old = new List<string>();
            foreach (var kv in nonces) if ((now - kv.Value).TotalSeconds > 180) old.Add(kv.Key);
            foreach (var k in old) nonces.Remove(k);
            if (nonces.ContainsKey(p[3])) return "ERR|repetida";
            nonces[p[3]] = now;
        }
        Log("Orden: " + p[1]);
        switch (p[1])
        {
            case "ping": return "OK|guardián activo · Kairo " + (KairoRunning() ? "abierto" : "cerrado");
            case "start": EnsureTailscale(); return StartKairo();
            case "shutdown": return Power("/s /t 30", "Apagado en 30 s");
            case "restart": return Power("/r /t 30", "Reinicio en 30 s");
            case "cancel": { var r = Power("/a", "Apagado cancelado"); return r.StartsWith("ERR") ? "OK|No había ningún apagado programado" : r; }
            case "sleep": new Thread(() => { Thread.Sleep(1500); SetSuspendState(false, false, false); }).Start(); return "OK|Suspendiendo";
            default: return Fail("orden desconocida");
        }
    }

    // Los errores se explican solo 10 veces por minuto. No se bloquea a nadie: con una clave de 256 bits no hay fuerza bruta
    // posible, y un bloqueo serviría para que cualquiera de la red dejara al dueño sin mando.
    string Fail(string why)
    {
        var now = DateTime.UtcNow;
        lock (fails)
        {
            fails.RemoveAll(t => (now - t).TotalSeconds > 60);
            if (fails.Count >= 10) return null;
            fails.Add(now);
        }
        return "ERR|" + why;
    }

    static string Hex(byte[] b) { return BitConverter.ToString(b).Replace("-", "").ToLowerInvariant(); }

    static bool SlowEquals(string a, string b)
    {
        if (a.Length != b.Length) return false;
        int r = 0;
        for (int i = 0; i < a.Length; i++) r |= a[i] ^ b[i];
        return r == 0;
    }

    static string Power(string args, string ok)
    {
        var p = Process.Start(new ProcessStartInfo(Path.Combine(Environment.SystemDirectory, "shutdown.exe"), args + " /c \"Kairo: orden desde el móvil\"") { CreateNoWindow = true, UseShellExecute = false });
        p.WaitForExit(5000);
        return (p.ExitCode == 0 ? "OK|" : "ERR|") + (p.ExitCode == 0 ? ok : "Windows lo rechazó (código " + p.ExitCode + ")");
    }

    // ───────── Tailscale ─────────
    static void EnsureTailscale()
    {
        try
        {
            using (var s = new ServiceController("Tailscale"))
            {
                if (s.Status == ServiceControllerStatus.Stopped) { s.Start(); Log("Tailscale estaba parado: arrancado"); }
            }
        }
        catch { return; /* Tailscale no instalado */ }
        // El servicio solo no basta: sin «Ejecutar desatendido», Tailscale conecta cuando su app de la bandeja está abierta.
        var ipn = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.ProgramFiles), "Tailscale", "tailscale-ipn.exe");
        if (File.Exists(ipn) && Process.GetProcessesByName("tailscale-ipn").Length == 0 && WTSGetActiveConsoleSessionId() != 0xFFFFFFFF)
        {
            string err;
            if (LaunchInSession(ipn, "", out err)) Log("App de Tailscale abierta en la sesión del usuario");
        }
    }

    // ───────── Abrir Kairo en la sesión del usuario ─────────
    static bool KairoRunning() { return Process.GetProcessesByName("kairo").Length > 0; }

    static string StartKairo()
    {
        if (KairoRunning()) return "OK|Kairo ya estaba abierto";
        var exe = Path.Combine(AppDomain.CurrentDomain.BaseDirectory, "kairo.exe");
        if (!File.Exists(exe)) return "ERR|No encuentro kairo.exe junto al guardián";
        string err;
        if (!LaunchInSession(exe, "--minimized", out err)) return "ERR|" + err;
        Log("Kairo abierto en la sesión del usuario");
        return "OK|Kairo abierto en la bandeja";
    }

    /// Abre un programa en la sesión del usuario que tiene la pantalla (no como SYSTEM).
    static bool LaunchInSession(string exe, string args, out string error)
    {
        error = null;
        uint session = WTSGetActiveConsoleSessionId();
        IntPtr token;
        if (session == 0xFFFFFFFF || !WTSQueryUserToken(session, out token))
        {
            error = "Nadie ha iniciado sesión en Windows: se abrirá cuando entres";
            return false;
        }
        IntPtr dup = IntPtr.Zero, env = IntPtr.Zero;
        try
        {
            if (!DuplicateTokenEx(token, 0x10000000, IntPtr.Zero, 2, 1, out dup)) { error = "token"; return false; }
            CreateEnvironmentBlock(out env, dup, false);
            var si = new STARTUPINFO { cb = Marshal.SizeOf(typeof(STARTUPINFO)), lpDesktop = "winsta0\\default" };
            PROCESS_INFORMATION pi;
            var cmd = "\"" + exe + "\"" + (args.Length > 0 ? " " + args : "");
            if (!CreateProcessAsUser(dup, exe, cmd, IntPtr.Zero, IntPtr.Zero, false, 0x00000400, env, Path.GetDirectoryName(exe), ref si, out pi))
            {
                error = "No se pudo abrir (" + Marshal.GetLastWin32Error() + ")";
                return false;
            }
            CloseHandle(pi.hProcess);
            CloseHandle(pi.hThread);
            return true;
        }
        finally
        {
            if (env != IntPtr.Zero) DestroyEnvironmentBlock(env);
            if (dup != IntPtr.Zero) CloseHandle(dup);
            CloseHandle(token);
        }
    }

    static void Log(string s)
    {
        try
        {
            Directory.CreateDirectory(Dir);
            var fi = new FileInfo(LogFile);
            if (fi.Exists && fi.Length > 200000) fi.Delete();
            File.AppendAllText(LogFile, DateTime.Now.ToString("yyyy-MM-dd HH:mm:ss ") + s + Environment.NewLine);
        }
        catch { }
    }

    // ───────── Win32 ─────────
    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
    struct STARTUPINFO
    {
        public int cb; public string lpReserved; public string lpDesktop; public string lpTitle;
        public int dwX, dwY, dwXSize, dwYSize, dwXCountChars, dwYCountChars, dwFillAttribute, dwFlags;
        public short wShowWindow, cbReserved2; public IntPtr lpReserved2, hStdInput, hStdOutput, hStdError;
    }
    [StructLayout(LayoutKind.Sequential)]
    struct PROCESS_INFORMATION { public IntPtr hProcess, hThread; public int dwProcessId, dwThreadId; }

    [DllImport("kernel32.dll")] static extern uint WTSGetActiveConsoleSessionId();
    [DllImport("wtsapi32.dll", SetLastError = true)] static extern bool WTSQueryUserToken(uint session, out IntPtr token);
    [DllImport("advapi32.dll", SetLastError = true)] static extern bool DuplicateTokenEx(IntPtr t, uint access, IntPtr attr, int level, int type, out IntPtr dup);
    [DllImport("userenv.dll", SetLastError = true)] static extern bool CreateEnvironmentBlock(out IntPtr env, IntPtr token, bool inherit);
    [DllImport("userenv.dll")] static extern bool DestroyEnvironmentBlock(IntPtr env);
    [DllImport("advapi32.dll", SetLastError = true, CharSet = CharSet.Unicode)]
    static extern bool CreateProcessAsUser(IntPtr token, string app, string cmd, IntPtr pa, IntPtr ta, bool inherit, uint flags, IntPtr env, string dir, ref STARTUPINFO si, out PROCESS_INFORMATION pi);
    [DllImport("kernel32.dll")] static extern bool CloseHandle(IntPtr h);
    [DllImport("powrprof.dll")] static extern bool SetSuspendState(bool hibernate, bool force, bool disableWake);
}
