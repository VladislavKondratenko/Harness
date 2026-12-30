using CSharpStyleCheck.Reporting;
using CSharpStyleCheck.Sources;

namespace CSharpStyleCheck.Checks;

/// <summary>One check of one rule over the syntax tree of a file.</summary>
internal interface IStyleCheck
{
    public IEnumerable<Finding> Check(SourceFile file);
}
