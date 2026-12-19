[StagingDefinition = [Kind = "FastCopy"]]
section Section1;
[DataDestinations = {[Definition = [Kind = "Reference", QueryName = "Query_DataDestination", IsNewTarget = true], Settings = [Kind = "Manual", AllowCreation = true, ColumnSettings = [Mappings = {[SourceColumnName = "Division", DestinationColumnName = "Division"], [SourceColumnName = "Item", DestinationColumnName = "Item"]}], DynamicSchema = false, UpdateMethod = [Kind = "Replace"], TypeSettings = [Kind = "Table"]]]}]
shared Query = let
  Source = SharePoint.Files("https://thlfoods.sharepoint.com/sites/ReportingDataAnalytics", [ApiVersion = 15]),
  #"Filtered rows" = Table.SelectRows(Source, each ([Name] = "Item List For Penetration Program.xlsx")),
  Navigation = #"Filtered rows"{[Name = "Item List For Penetration Program.xlsx", #"Folder Path" = "https://thlfoods.sharepoint.com/sites/ReportingDataAnalytics/Shared Documents/Sales/Excel/"]}[Content],
  #"Imported Excel workbook" = Excel.Workbook(Navigation, null, true),
  #"Navigation 1" = #"Imported Excel workbook"{[Item = "Item List", Kind = "Sheet"]}[Data],
  #"Promoted headers" = Table.PromoteHeaders(#"Navigation 1", [PromoteAllScalars = true]),
  #"Changed column type" = Table.TransformColumnTypes(#"Promoted headers", {{"Division", type text}, {"Item", type text}})
in
  #"Changed column type";
shared Query_DataDestination = let
  Pattern = Fabric.Warehouse([CreateNavigationProperties = false, HierarchicalNavigation = true]),
  Navigation_1 = Pattern{[workspaceId = "."]}[Data],
  Navigation_2 = Navigation_1{[displayName = "Reporting"]}[Data],
  Navigation_3 = Navigation_2{[Schema = "snapshots"]}[Data],
  TableNavigation = Navigation_3{[Name = "ItemListForPenetrationProgram"]}?[Data]?
in
  TableNavigation;
