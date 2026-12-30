namespace CSharpStyleCheck.Sources;

/// <summary>Path for output: relative to the current folder, with `/`; outside it — absolute.</summary>
internal static class PathDisplay
{
    private const string ParentPrefix = "..";

    public static string Format(string path, string baseDirectory)
    {
        string absolute = Path.GetFullPath(path);
        string relative = Path.GetRelativePath(baseDirectory, absolute);
        bool isOutside = relative.StartsWith(ParentPrefix, StringComparison.Ordinal) || Path.IsPathRooted(relative);
        string chosen = isOutside ? absolute : relative;
        return chosen.Replace('\\', '/');
    }
}
