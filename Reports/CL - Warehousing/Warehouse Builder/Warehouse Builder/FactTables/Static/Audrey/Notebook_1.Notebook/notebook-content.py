# Fabric notebook source

# METADATA ********************

# META {
# META   "kernel_info": {
# META     "name": "synapse_pyspark"
# META   },
# META   "dependencies": {
# META     "lakehouse": {
# META       "default_lakehouse": "cd318b2f-d877-4348-b0de-f3cda309d077",
# META       "default_lakehouse_name": "LH_CSF_D365_Insights",
# META       "default_lakehouse_workspace_id": "d73eb3f3-afa9-4ba8-82ff-a5e57c213928",
# META       "known_lakehouses": [
# META         {
# META           "id": "cd318b2f-d877-4348-b0de-f3cda309d077"
# META         }
# META       ]
# META     },
# META     "warehouse": {
# META       "known_warehouses": []
# META     }
# META   }
# META }

# CELL ********************

df=spark.read.table("dbo.sales_demand")
display(df)
df.count()




# METADATA ********************

# META {
# META   "language": "python",
# META   "language_group": "synapse_pyspark"
# META }

# CELL ********************


df = spark.table("sales_demand")

print("Current count:", df.count())

# METADATA ********************

# META {
# META   "language": "python",
# META   "language_group": "synapse_pyspark"
# META }
