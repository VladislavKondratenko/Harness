using CSharpStyleCheck.Checks;
using CSharpStyleCheck.Checks.Names;
using CSharpStyleCheck.Reporting;
using CSharpStyleCheck.Sources;

namespace CSharpStyleCheck.Cli;

/// <summary>Точка входу без прив'язки до консолі: код виходу 0 — знахідок немає, 1 — є, 2 — помилка аргументів чи словника проєкту.</summary>
internal static class StyleCheckApplication
{
    private const int ExitClean = 0;
    private const int ExitFindings = 1;
    private const int ExitUsageError = 2;

    public static int Run(IReadOnlyList<string> arguments, TextWriter output, TextWriter error)
    {
        string baseDirectory = Directory.GetCurrentDirectory();
        CommandLineOptions options = CommandLineParser.Parse(arguments);
        LocalVocabulary vocabulary = LocalVocabularyReader.Read(baseDirectory);
        string? problem = options.Error ?? vocabulary.Error;
        if (problem is not null)
        {
            error.WriteLine($"Помилка: {problem}");
            return ExitUsageError;
        }

        IReadOnlyList<string> files = SourceFileCollector.Collect(options.Paths);
        StyleRunner runner = new(CheckCatalog.ListAll(vocabulary));
        List<Finding> findings = runner.Run(files, baseDirectory);
        foreach (string line in FindingFormatter.Format(findings, options.Summary))
        {
            output.WriteLine(line);
        }

        return findings.Count == 0 ? ExitClean : ExitFindings;
    }
}
