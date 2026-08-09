using System;
using System.Diagnostics;
using System.IO;
using System.Reflection;

namespace IT_Support_Toolkit
{
    class Program
    {
        static void Main(string[] args)
        {
            try
            {
                string exePath = Assembly.GetExecutingAssembly().Location;
                string exeDir = Path.GetDirectoryName(exePath);
                string scriptPath = Path.Combine(exeDir, "scripts", "IT-Toolkit.ps1");
                
                if (!File.Exists(scriptPath))
                {
                    // Fallback to current directory for development/testing
                    scriptPath = Path.Combine(Environment.CurrentDirectory, "scripts", "IT-Toolkit.ps1");
                    if (!File.Exists(scriptPath))
                    {
                        Console.WriteLine("Error: Could not find the required script at: " + scriptPath);
                        Console.WriteLine("Please ensure the application is installed correctly.");
                        Console.WriteLine("Press any key to exit...");
                        Console.ReadKey();
                        return;
                    }
                }

                // Use Process-scoped execution policy to avoid modifying system-wide security
                ProcessStartInfo psi = new ProcessStartInfo();
                psi.FileName = "powershell.exe";
                psi.Arguments = string.Format("-NoProfile -ExecutionPolicy Bypass -File \"{0}\"", scriptPath);
                
                // UseShellExecute = true ensures PowerShell gets its own native console window
                psi.UseShellExecute = true;
                
                Process p = Process.Start(psi);
                p.WaitForExit();
            }
            catch (Exception ex)
            {
                Console.WriteLine("A fatal error occurred while starting the toolkit:");
                Console.WriteLine(ex.Message);
                Console.WriteLine("Press any key to exit...");
                Console.ReadKey();
            }
        }
    }
}
