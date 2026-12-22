using System.Windows;
using System.Windows.Markup;
namespace Onset;

/// Dark versions of the standard scroll bar, switch, slider and menu, used by every window.
static class Controls {
    public static ResourceDictionary Styles => (ResourceDictionary)XamlReader.Parse("""
<ResourceDictionary xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml">
  <ControlTemplate x:Key="Nothing" TargetType="RepeatButton"><Border Background="Transparent"/></ControlTemplate>
  <Style TargetType="ScrollBar"><Setter Property="Background" Value="Transparent"/><Setter Property="Width" Value="10"/><Setter Property="MinWidth" Value="10"/><Setter Property="Template"><Setter.Value>
    <ControlTemplate TargetType="ScrollBar"><Grid Background="Transparent"><Track x:Name="PART_Track" IsDirectionReversed="True">
      <Track.DecreaseRepeatButton><RepeatButton Command="ScrollBar.PageUpCommand" Template="{StaticResource Nothing}" Focusable="False"/></Track.DecreaseRepeatButton>
      <Track.IncreaseRepeatButton><RepeatButton Command="ScrollBar.PageDownCommand" Template="{StaticResource Nothing}" Focusable="False"/></Track.IncreaseRepeatButton>
      <Track.Thumb><Thumb MinHeight="28"><Thumb.Template><ControlTemplate TargetType="Thumb"><Border Background="#50FFFFFF" CornerRadius="2.5" Margin="3,2,2,2"/></ControlTemplate></Thumb.Template></Thumb></Track.Thumb>
    </Track></Grid></ControlTemplate></Setter.Value></Setter></Style>
  <Style TargetType="CheckBox"><Setter Property="Cursor" Value="Hand"/><Setter Property="Template"><Setter.Value>
    <ControlTemplate TargetType="CheckBox"><Border x:Name="Back" Width="42" Height="24" CornerRadius="12" Background="#34FFFFFF"><Ellipse x:Name="Knob" Width="18" Height="18" Fill="White" HorizontalAlignment="Left" Margin="3"/></Border>
      <ControlTemplate.Triggers><Trigger Property="IsChecked" Value="True"><Setter TargetName="Back" Property="Background" Value="{DynamicResource Accent}"/><Setter TargetName="Knob" Property="HorizontalAlignment" Value="Right"/></Trigger></ControlTemplate.Triggers></ControlTemplate></Setter.Value></Setter></Style>
  <Style TargetType="Slider"><Setter Property="Cursor" Value="Hand"/><Setter Property="IsMoveToPointEnabled" Value="True"/><Setter Property="Template"><Setter.Value>
    <ControlTemplate TargetType="Slider"><Grid Background="Transparent" Height="22"><Border Height="4" CornerRadius="2" Background="#34FFFFFF"/><Track x:Name="PART_Track">
      <Track.DecreaseRepeatButton><RepeatButton Command="Slider.DecreaseLarge" Focusable="False"><RepeatButton.Template><ControlTemplate TargetType="RepeatButton"><Grid Background="Transparent"><Border Height="4" CornerRadius="2" Background="{DynamicResource Accent}"/></Grid></ControlTemplate></RepeatButton.Template></RepeatButton></Track.DecreaseRepeatButton>
      <Track.IncreaseRepeatButton><RepeatButton Command="Slider.IncreaseLarge" Template="{StaticResource Nothing}" Focusable="False"/></Track.IncreaseRepeatButton>
      <Track.Thumb><Thumb><Thumb.Template><ControlTemplate TargetType="Thumb"><Ellipse Width="16" Height="16" Fill="White"/></ControlTemplate></Thumb.Template></Thumb></Track.Thumb>
    </Track></Grid></ControlTemplate></Setter.Value></Setter></Style>
  <Style TargetType="ContextMenu"><Setter Property="Foreground" Value="#F2F5FA"/><Setter Property="FontFamily" Value="/Onset;component/fonts/#Onset Inter, Segoe UI"/><Setter Property="FontSize" Value="13"/><Setter Property="Template"><Setter.Value>
    <ControlTemplate TargetType="ContextMenu"><Border Background="#1A202B" BorderBrush="#30FFFFFF" BorderThickness="1" CornerRadius="8" Padding="4"><StackPanel IsItemsHost="True"/></Border></ControlTemplate></Setter.Value></Setter></Style>
  <Style TargetType="MenuItem"><Setter Property="Foreground" Value="#F2F5FA"/><Setter Property="Template"><Setter.Value>
    <ControlTemplate TargetType="MenuItem"><Border x:Name="Back" Background="Transparent" CornerRadius="5" Padding="12,7,24,7"><ContentPresenter ContentSource="Header"/></Border>
      <ControlTemplate.Triggers><Trigger Property="IsHighlighted" Value="True"><Setter TargetName="Back" Property="Background" Value="#2AFFFFFF"/></Trigger></ControlTemplate.Triggers></ControlTemplate></Setter.Value></Setter></Style>
</ResourceDictionary>
""");
}
