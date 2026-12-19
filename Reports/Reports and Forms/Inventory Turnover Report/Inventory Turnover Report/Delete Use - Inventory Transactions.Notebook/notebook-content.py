# Fabric notebook source

# METADATA ********************

# META {
# META   "kernel_info": {
# META     "name": "synapse_pyspark"
# META   },
# META   "dependencies": {
# META     "lakehouse": {
# META       "default_lakehouse": "2dd90393-b6f0-4a18-92ae-0ff64532ce1f",
# META       "default_lakehouse_name": "LH_CSF_D365_Raw",
# META       "default_lakehouse_workspace_id": "d73eb3f3-afa9-4ba8-82ff-a5e57c213928",
# META       "known_lakehouses": [
# META         {
# META           "id": "2dd90393-b6f0-4a18-92ae-0ff64532ce1f"
# META         }
# META       ]
# META     }
# META   }
# META }

# CELL ********************

from pyspark.sql import functions as F

df = spark.read.table("LH_CSF_D365_Raw.dbo.inventtrans_partitioned")

df.filter(
    F.to_date("datephysical") == "2027-01-03"
).count()

# METADATA ********************

# META {
# META   "language": "python",
# META   "language_group": "synapse_pyspark",
# META   "frozen": true,
# META   "editable": false
# META }

# CELL ********************

from pyspark.sql import functions as F

display(
    spark.read.table("LH_CSF_D365_Raw.dbo.inventtrans_partitioned")
         .filter(F.to_date("datephysical") == "2027-01-03")
         .select(
             "recid",
             "itemid",
             "inventtransorigin",
             "datephysical",
             "qty"
         )
)

# METADATA ********************

# META {
# META   "language": "python",
# META   "language_group": "synapse_pyspark",
# META   "frozen": true,
# META   "editable": false
# META }

# CELL ********************

from delta.tables import DeltaTable

t = DeltaTable.forName(
    spark,
    "LH_CSF_D365_Raw.dbo.inventtrans_partitioned"
)

t.delete(
    "to_date(datephysical) = '2027-01-03'"
)

# METADATA ********************

# META {
# META   "language": "python",
# META   "language_group": "synapse_pyspark",
# META   "frozen": true,
# META   "editable": false
# META }

# MARKDOWN ********************

# check after delete

# CELL ********************

spark.read.table(
    "LH_CSF_D365_Raw.dbo.inventtrans_partitioned"
).filter(
    F.to_date("datephysical") == "2027-01-03"
).count()

# METADATA ********************

# META {
# META   "language": "python",
# META   "language_group": "synapse_pyspark",
# META   "frozen": true,
# META   "editable": false
# META }
