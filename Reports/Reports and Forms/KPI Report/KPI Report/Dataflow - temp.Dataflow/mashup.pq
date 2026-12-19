[StagingDefinition = [Kind = "FastCopy"]]
section Section1;
[DataDestinations = {[Definition = [Kind = "Reference", QueryName = "Sheet2_DataDestination", IsNewTarget = true], Settings = [Kind = "Manual", AllowCreation = true, ColumnSettings = [Mappings = {[SourceColumnName = "FiscalYear", DestinationColumnName = "FiscalYear"], [SourceColumnName = "FiscalMonth", DestinationColumnName = "FiscalMonth"], [SourceColumnName = "Section", DestinationColumnName = "Section"], [SourceColumnName = "SectionOrder", DestinationColumnName = "SectionOrder"], [SourceColumnName = "Region", DestinationColumnName = "Region"], [SourceColumnName = "Site", DestinationColumnName = "Site"], [SourceColumnName = "Type", DestinationColumnName = "Type"], [SourceColumnName = "TypeOrder", DestinationColumnName = "TypeOrder"], [SourceColumnName = "Actual", DestinationColumnName = "Actual"], [SourceColumnName = "Budget", DestinationColumnName = "Budget"]}], DynamicSchema = false, UpdateMethod = [Kind = "Replace"], TypeSettings = [Kind = "Table"]]]}]
shared Sheet2 = let
  Source = Excel.Workbook(Web.Contents("https://thlfoods-my.sharepoint.com/personal/jessica_hu_thlfoods_com/Documents/Apps/Microsoft Power Query/Uploaded Files/KPI Report Import 3.xlsx"), null, true),
  #"Navigation 1" = Source{[Item = "Sheet2", Kind = "Sheet"]}[Data],
  #"Promoted headers" = Table.PromoteHeaders(#"Navigation 1", [PromoteAllScalars = true]),
  #"Changed column type" = Table.TransformColumnTypes(#"Promoted headers", {{"FiscalYear", Int64.Type}, {"FiscalMonth", Int64.Type}, {"Section", type text}, {"SectionOrder", Int64.Type}, {"Region", type text}, {"Site", type text}, {"Type", type text}, {"TypeOrder", Int64.Type}, {"Actual", type number}, {"Budget", type number}})
in
  #"Changed column type";
shared Sheet2_DataDestination = let
  Pattern = Fabric.Warehouse([CreateNavigationProperties = false]),
  Navigation_1 = Pattern{[workspaceId = "40954703-5d4a-4ba0-a4b5-284c8857d90f"]}[Data],
  Navigation_2 = Navigation_1{[warehouseId = "5d4bcc61-d179-4219-88cf-4772ebce9a5a"]}[Data],
  TableNavigation = Navigation_2{[Item = "KPIReportLegacy", Schema = "dbo"]}?[Data]?
in
  TableNavigation;
