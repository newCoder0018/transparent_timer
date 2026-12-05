using System;
using System.IO;
using System.Windows.Forms;

namespace OverlayHelper
{
    internal static class Program
    {
        [STAThread]
        static void Main()
        {
            var logPath = Path.Combine(Path.GetTempPath(), "OverlayHelper.log");
            void Log(string message)
            {
                try
                {
                    File.AppendAllText(logPath, $"{DateTime.Now:O} {message}{Environment.NewLine}");
                }
                catch { }
            }

            try
            {
                Log("OverlayHelper starting...");
                ApplicationConfiguration.Initialize();
                Application.Run(new OverlayForm());
                Log("OverlayHelper exiting normally.");
            }
            catch (Exception ex)
            {
                Log($"OverlayHelper crashed: {ex}");
                throw;
            }
        }
    }
}
