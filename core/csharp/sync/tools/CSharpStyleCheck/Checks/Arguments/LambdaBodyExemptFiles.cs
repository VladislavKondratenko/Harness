namespace CSharpStyleCheck.Checks.Arguments;

/// <summary>
/// Files where S22 is not checked inside lambda bodies: EF queries cannot be broken into variables (expression tree),
/// and library builder lambdas in configuration are nested by API design. Edit the set only here.
/// </summary>
internal static class LambdaBodyExemptFiles
{
    private static readonly char[] PathSeparators = ['/', '\\'];

    private static readonly string[] FileNameSuffixes = ["Repository.cs", "Configuration.cs", "Extensions.cs"];

    private static readonly string[] FileNames = ["Registrations.cs", "Program.cs"];

    private static readonly string[] DirectoryNames = ["Repositories"];

    public static bool IsExempt(string path)
    {
        string[] segments = path.Split(PathSeparators);
        string fileName = segments[^1];
        bool hasExemptName = FileNames.Contains(fileName);
        bool hasExemptSuffix = FileNameSuffixes.Any(suffix => fileName.EndsWith(suffix, StringComparison.Ordinal));
        bool isInExemptDirectory = segments[..^1].Intersect(DirectoryNames).Any();
        return hasExemptName || hasExemptSuffix || isInExemptDirectory;
    }
}
