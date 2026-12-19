[StagingDefinition = [Kind = "FastCopy"]]
section Section1;
[DataDestinations = {[Definition = [Kind = "Reference", QueryName = "Query_DataDestination", IsNewTarget = true], Settings = [Kind = "Manual", AllowCreation = true, ColumnSettings = [Mappings = {[SourceColumnName = "accountnum", DestinationColumnName = "accountnum"], [SourceColumnName = "custname", DestinationColumnName = "custname"], [SourceColumnName = "Banner", DestinationColumnName = "Banner"], [SourceColumnName = "Market", DestinationColumnName = "Market"], [SourceColumnName = "Type", DestinationColumnName = "Type"], [SourceColumnName = "Sales Manager", DestinationColumnName = "Sales Manager"], [SourceColumnName = "Salesperson", DestinationColumnName = "Salesperson"], [SourceColumnName = "Attribute", DestinationColumnName = "Attribute"], [SourceColumnName = "SalesBudget2027", DestinationColumnName = "SalesBudget2027"], [SourceColumnName = "SalesGP$", DestinationColumnName = "SalesGP$"], [SourceColumnName = "FinanceBudget", DestinationColumnName = "FinanceBudget"], [SourceColumnName = "FinanceGP$", DestinationColumnName = "FinanceGP$"], [SourceColumnName = "SalesCOGS", DestinationColumnName = "SalesCOGS"], [SourceColumnName = "FinanceCOGS", DestinationColumnName = "FinanceCOGS"], [SourceColumnName = "Period", DestinationColumnName = "Period"]}], DynamicSchema = false, UpdateMethod = [Kind = "Replace"], TypeSettings = [Kind = "Table"]]]}]
shared Query = let
  Source = SharePoint.Files("https://thlfoods.sharepoint.com/sites/ReportingDataAnalytics", [ApiVersion = 15]),
  Filter = Table.SelectRows(Source, each [Name] = "2027Budget.xlsx"),
  GetFile = Filter{[Name = "2027Budget.xlsx", #"Folder Path" = "https://thlfoods.sharepoint.com/sites/ReportingDataAnalytics/Shared Documents/Finance/Forms/"]}[Content],
  ImportExcel = Excel.Workbook(#"GetFile", null, true),
  Financial = #"ImportExcel"{[Item="Financial", Kind="Sheet"]}[Data],
  PromoteHeader = Table.PromoteHeaders(
    #"Financial",
    [PromoteAllScalars=true]
),
  RenameColumn = Table.RenameColumns(
    PromoteHeader,
    {{"Sales Final", "SalesBudget2027"},
{"GP$ Final", "SalesGP$"},{"Sales FF","FinanceBudget"},{"GP$ FF", "FinanceGP$"}}
),
  Round = Table.TransformColumns(
    #"RenameColumn",
    {
        {"SalesBudget2027", each Number.Round(_, 0), Int64.Type},
        {"SalesGP$", each Number.Round(_, 0), Int64.Type},
        {"FinanceBudget", each Number.Round(_, 0), Int64.Type},
        {"FinanceGP$", each Number.Round(_, 0), Int64.Type}
    }
),
  SalesCOGS = Table.AddColumn(
    Round,
    "SalesCOGS",
    each [SalesBudget2027] - [#"SalesGP$"],
    type number
),
  FinanceCOGS = Table.AddColumn(
    #"SalesCOGS",
    "FinanceCOGS",
    each [FinanceBudget] - [#"FinanceGP$"],
    type number
),
  #"Add Period" = Table.AddColumn(
    #"FinanceCOGS",
    "Period",
    each Text.Upper(
        Text.BeforeDelimiter(
            [Attribute] & "(",
            "("
        )
    ),
    type text
),
  ReplaceEmpty = Table.ReplaceValue(
    #"Add Period",
    null,
    0,
    Replacer.ReplaceValue,
    {"SalesBudget2027", "SalesGP$", "FinanceBudget", "FinanceGP$"}
),
  #"Changed column type 1" = Table.TransformColumnTypes(ReplaceEmpty, {{"accountnum", type text}, {"custname", type text}, {"Banner", type text}, {"Market", type text}, {"Type", type text}, {"Sales Manager", type text}, {"Salesperson", type text}, {"Attribute", type text}})
in
  #"Changed column type 1";
shared Query_DataDestination = let
  Pattern = Fabric.Warehouse([CreateNavigationProperties = false, HierarchicalNavigation = true]),
  Navigation_1 = Pattern{[workspaceId = "."]}[Data],
  Navigation_2 = Navigation_1{[displayName = "Reporting"]}[Data],
  Navigation_3 = Navigation_2{[Schema = "datamart"]}[Data],
  TableNavigation = Navigation_3{[Name = "2027Budget"]}?[Data]?
in
  TableNavigation;
