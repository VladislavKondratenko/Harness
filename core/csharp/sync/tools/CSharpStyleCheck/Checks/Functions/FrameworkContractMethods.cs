using Microsoft.CodeAnalysis;
using Microsoft.CodeAnalysis.CSharp.Syntax;

namespace CSharpStyleCheck.Checks.Functions;

/// <summary>
/// Implementations of external framework interface methods (`ILogger.Log`, `IAsyncActionFilter.OnActionExecutionAsync`,
/// `IAuthorizationMiddlewareResultHandler.HandleAsync`): the framework sets name and parameters, so C1 and S13 do not
/// check them. A method counts as an implementation if the type names the interface directly in its base list (implicit
/// implementation) or the method is implemented explicitly (`void ILogger.Log(...)`).
/// </summary>
internal static class FrameworkContractMethods
{
    private static readonly Dictionary<string, HashSet<string>> MethodsByInterface = new(StringComparer.Ordinal)
    {
        ["ILogger"] = ["Log", "IsEnabled", "BeginScope"],
        ["IAsyncActionFilter"] = ["OnActionExecutionAsync"],
        ["IAuthorizationMiddlewareResultHandler"] = ["HandleAsync"],
        ["IServiceMethodProvider"] = ["OnServiceMethodDiscovery"],
    };

    public static bool IsImplementation(SyntaxNode node)
    {
        if (node is not MethodDeclarationSyntax method || method.Parent is not TypeDeclarationSyntax type)
        {
            return false;
        }

        string methodName = method.Identifier.Text;
        if (method.ExplicitInterfaceSpecifier is not null)
        {
            string explicitInterface = ExtractName(method.ExplicitInterfaceSpecifier.Name);
            return IsDeclared(explicitInterface, methodName);
        }

        IEnumerable<BaseTypeSyntax> baseTypes = type.BaseList?.Types ?? Enumerable.Empty<BaseTypeSyntax>();
        return baseTypes.Any(baseType => IsDeclared(ExtractName(baseType.Type), methodName));
    }

    private static bool IsDeclared(string interfaceName, string methodName)
    {
        return MethodsByInterface.TryGetValue(interfaceName, out HashSet<string>? methods) && methods.Contains(methodName);
    }

    private static string ExtractName(TypeSyntax type)
    {
        TypeSyntax simpleType = type is QualifiedNameSyntax qualified ? qualified.Right : type;
        return simpleType is SimpleNameSyntax simple ? simple.Identifier.Text : string.Empty;
    }
}
