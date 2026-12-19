[StagingDefinition = [Kind = "FastCopy"]]
section Section1;
[DataDestinations = {[Definition = [Kind = "Reference", QueryName = "A&P_Support_DataDestination", IsNewTarget = false], Settings = [Kind = "Manual", AllowCreation = false, ColumnSettings = [Mappings = {[SourceColumnName = "Period", DestinationColumnName = "Period"], [SourceColumnName = "Team", DestinationColumnName = "Team"], [SourceColumnName = "Salesperson", DestinationColumnName = "Salesperson"], [SourceColumnName = "Amount", DestinationColumnName = "Amount"]}], DynamicSchema = false, UpdateMethod = [Kind = "Replace"], TypeSettings = [Kind = "Table"]]]}]
shared #"A&P_Support" = let
  Source = SharePoint.Files("https://thlfoods.sharepoint.com/sites/ReportingDataAnalytics", [ApiVersion = 15]),
  #"Filtered rows" = Table.SelectRows(Source, each ([Name] = "A&P Support.xlsx")),
  Navigation = #"Filtered rows"{[Name = "A&P Support.xlsx", #"Folder Path" = "https://thlfoods.sharepoint.com/sites/ReportingDataAnalytics/Shared Documents/Marketing/A&P Support/"]}[Content],
  #"Imported Excel workbook" = Excel.Workbook(Navigation, null, true),
  #"Navigation 1" = #"Imported Excel workbook"{[Item = "Summary", Kind = "Sheet"]}[Data],
  #"Promoted headers" = Table.PromoteHeaders(#"Navigation 1", [PromoteAllScalars = true]),
  #"Changed column type" = Table.TransformColumnTypes(#"Promoted headers", {{"Period", Int64.Type}, {"Salesperson", type text}, {"Amount", type number}, {"Team", type text}})
in
  #"Changed column type";
shared #"A&P_Support_DataDestination" = let
  Pattern = Fabric.Warehouse([CreateNavigationProperties = false, HierarchicalNavigation = true]),
  Navigation_1 = Pattern{[workspaceId = "."]}[Data],
  Navigation_2 = Navigation_1{[displayName = "Reporting"]}[Data],
  Navigation_3 = Navigation_2{[Schema = "datamart"]}[Data],
  TableNavigation = Navigation_3{[Name = "AdvertisingAndPromotionSupportBySalespersons"]}[Data]
in
  TableNavigation;
