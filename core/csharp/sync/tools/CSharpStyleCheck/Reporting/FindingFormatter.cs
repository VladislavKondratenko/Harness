namespace CSharpStyleCheck.Reporting;

/// <summary>Formats findings: the full list or only counts per rule; both end with the "Total" line.</summary>
internal static class FindingFormatter
{
    public static IEnumerable<string> Format(IReadOnlyList<Finding> findings, bool summary)
    {
        IEnumerable<string> body = summary ? FormatRuleCounts(findings) : findings.Select(FormatLine);
        return body.Append($"Total: {findings.Count}");
    }

    public static string FormatLine(Finding finding)
    {
        return $"{finding.Path}:{finding.Line}: [{finding.Rule}] {finding.Message}";
    }

    private static IEnumerable<string> FormatRuleCounts(IReadOnlyList<Finding> findings)
    {
        IEnumerable<IGrouping<string, Finding>> groups = findings.GroupBy(finding => finding.Rule);
        return groups.OrderBy(group => group.Key, StringComparer.Ordinal).Select(group => $"{group.Key} {group.Count()}");
    }
}
