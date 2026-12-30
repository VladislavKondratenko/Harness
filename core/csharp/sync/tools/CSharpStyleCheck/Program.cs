using System.Text;
using CSharpStyleCheck.Cli;

namespace CSharpStyleCheck;

internal static class Program
{
    private static int Main(string[] args)
    {
        // Messages and paths are UTF-8 without BOM regardless of the Windows console encoding.
        Console.OutputEncoding = new UTF8Encoding(encoderShouldEmitUTF8Identifier: false);
        return StyleCheckApplication.Run(args, Console.Out, Console.Error);
    }
}
