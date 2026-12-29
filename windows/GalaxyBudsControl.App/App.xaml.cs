using System.Windows;
using GalaxyBudsControl.Core.Models;

namespace GalaxyBudsControl.App;

public partial class App : System.Windows.Application
{
    public void ApplyMonochromeTheme(AppearanceMode mode)
    {
        var themeUri = mode == AppearanceMode.Black
            ? new Uri("Themes/BlackTheme.xaml", UriKind.Relative)
            : new Uri("Themes/WhiteTheme.xaml", UriKind.Relative);

        var dictionaries = Resources.MergedDictionaries;
        if (dictionaries.Count > 0)
        {
            dictionaries[0] = new ResourceDictionary { Source = themeUri };
        }
        else
        {
            dictionaries.Add(new ResourceDictionary { Source = themeUri });
        }
    }
}
