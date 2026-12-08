window.MODELO_DBML = {
  "tables": [
    {
      "name": "DIM_HORA",
      "columns": [
        {
          "name": "SK_HORA",
          "type": "int",
          "primaryKey": true,
          "notNull": false,
          "note": ""
        },
        {
          "name": "HORA_NUM",
          "type": "int",
          "primaryKey": false,
          "notNull": false,
          "note": ""
        },
        {
          "name": "FRANJA",
          "type": "varchar",
          "primaryKey": false,
          "notNull": false,
          "note": ""
        },
        {
          "name": "ES_HORA_PICO",
          "type": "int",
          "primaryKey": false,
          "notNull": false,
          "note": ""
        }
      ],
      "note": "Grano: una fila por hora del día, de 0 a 23."
    },
    {
      "name": "DIM_PACIENTE",
      "columns": [
        {
          "name": "SK_PACIENTE",
          "type": "int",
          "primaryKey": true,
          "notNull": false,
          "note": ""
        },
        {
          "name": "CD_PACIENTE",
          "type": "int",
          "primaryKey": false,
          "notNull": false,
          "note": ""
        },
        {
          "name": "NM_PACIENTE",
          "type": "varchar",
          "primaryKey": false,
          "notNull": false,
          "note": ""
        },
        {
          "name": "ACTIVO",
          "type": "int",
          "primaryKey": false,
          "notNull": false,
          "note": ""
        }
      ],
      "note": "Grano: una fila por código de paciente; SK_PACIENTE es la clave sustituta."
    },
    {
      "name": "DIM_SERVICIO",
      "columns": [
        {
          "name": "SK_SERVICIO",
          "type": "int",
          "primaryKey": true,
          "notNull": false,
          "note": ""
        },
        {
          "name": "CD_ORI_ATE",
          "type": "int",
          "primaryKey": false,
          "notNull": false,
          "note": ""
        },
        {
          "name": "DS_ORI_ATE",
          "type": "varchar",
          "primaryKey": false,
          "notNull": false,
          "note": ""
        },
        {
          "name": "TIPO_SERVICIO",
          "type": "varchar",
          "primaryKey": false,
          "notNull": false,
          "note": ""
        },
        {
          "name": "SEDE",
          "type": "varchar",
          "primaryKey": false,
          "notNull": false,
          "note": ""
        },
        {
          "name": "REQUIERE_INTERNAMIENTO",
          "type": "int",
          "primaryKey": false,
          "notNull": false,
          "note": ""
        },
        {
          "name": "CATEGORIA",
          "type": "varchar",
          "primaryKey": false,
          "notNull": false,
          "note": ""
        },
        {
          "name": "ACTIVO",
          "type": "int",
          "primaryKey": false,
          "notNull": false,
          "note": ""
        }
      ],
      "note": "Grano: una fila por código de origen de atención CD_ORI_ATE."
    },
    {
      "name": "FACT_ATENCIONES",
      "columns": [
        {
          "name": "SK_ATENCION",
          "type": "int",
          "primaryKey": true,
          "notNull": false,
          "note": ""
        },
        {
          "name": "SISTEMA_ORIGEN",
          "type": "varchar",
          "primaryKey": false,
          "notNull": false,
          "note": ""
        },
        {
          "name": "CD_ATENDIMENTO",
          "type": "int",
          "primaryKey": false,
          "notNull": false,
          "note": ""
        },
        {
          "name": "SK_PACIENTE",
          "type": "int",
          "primaryKey": false,
          "notNull": false,
          "note": ""
        },
        {
          "name": "SK_FECHA_ATE",
          "type": "int",
          "primaryKey": false,
          "notNull": false,
          "note": ""
        },
        {
          "name": "SK_FECHA_ALTA",
          "type": "int",
          "primaryKey": false,
          "notNull": false,
          "note": ""
        },
        {
          "name": "SK_CONVENIO",
          "type": "int",
          "primaryKey": false,
          "notNull": false,
          "note": ""
        },
        {
          "name": "SK_SERVICIO",
          "type": "int",
          "primaryKey": false,
          "notNull": false,
          "note": ""
        },
        {
          "name": "SK_HORA_ATE",
          "type": "int",
          "primaryKey": false,
          "notNull": false,
          "note": ""
        },
        {
          "name": "HR_ATENDIMENTO",
          "type": "datetime",
          "primaryKey": false,
          "notNull": false,
          "note": ""
        },
        {
          "name": "HR_ALTA2",
          "type": "datetime",
          "primaryKey": false,
          "notNull": false,
          "note": ""
        },
        {
          "name": "DURACION_HORAS",
          "type": "int",
          "primaryKey": false,
          "notNull": false,
          "note": ""
        },
        {
          "name": "VL_CUENTA_FAT",
          "type": "decimal",
          "primaryKey": false,
          "notNull": false,
          "note": ""
        },
        {
          "name": "VL_HOSPITAL",
          "type": "decimal",
          "primaryKey": false,
          "notNull": false,
          "note": ""
        },
        {
          "name": "VL_AJENOS",
          "type": "decimal",
          "primaryKey": false,
          "notNull": false,
          "note": ""
        },
        {
          "name": "VL_DESCONTO",
          "type": "decimal",
          "primaryKey": false,
          "notNull": false,
          "note": ""
        },
        {
          "name": "VL_FACTURA",
          "type": "decimal",
          "primaryKey": false,
          "notNull": false,
          "note": ""
        },
        {
          "name": "VL_DUPLICATA",
          "type": "decimal",
          "primaryKey": false,
          "notNull": false,
          "note": ""
        },
        {
          "name": "VL_RECEBIDO",
          "type": "decimal",
          "primaryKey": false,
          "notNull": false,
          "note": ""
        },
        {
          "name": "VL_SALDO",
          "type": "decimal",
          "primaryKey": false,
          "notNull": false,
          "note": ""
        },
        {
          "name": "FLAG_SALDO_NEGATIVO",
          "type": "int",
          "primaryKey": false,
          "notNull": false,
          "note": ""
        },
        {
          "name": "FLAG_DISCREPANCIA",
          "type": "int",
          "primaryKey": false,
          "notNull": false,
          "note": ""
        },
        {
          "name": "FLAG_OUTLIER_TIEMPO",
          "type": "int",
          "primaryKey": false,
          "notNull": false,
          "note": ""
        },
        {
          "name": "ID_CARGA_ULTIMA",
          "type": "int",
          "primaryKey": false,
          "notNull": false,
          "note": ""
        },
        {
          "name": "FECHA_CARGA",
          "type": "datetime",
          "primaryKey": false,
          "notNull": false,
          "note": ""
        }
      ],
      "note": "Grano del procedimiento local: una fila por SISTEMA_ORIGEN + CD_ATENDIMENTO. Contrastar con la definición física instalada."
    },
    {
      "name": "sysdiagrams",
      "columns": [
        {
          "name": "name",
          "type": "varchar",
          "primaryKey": false,
          "notNull": false,
          "note": ""
        },
        {
          "name": "principal_id",
          "type": "int",
          "primaryKey": false,
          "notNull": false,
          "note": ""
        },
        {
          "name": "diagram_id",
          "type": "int",
          "primaryKey": true,
          "notNull": false,
          "note": ""
        },
        {
          "name": "version",
          "type": "int",
          "primaryKey": false,
          "notNull": false,
          "note": ""
        },
        {
          "name": "definition",
          "type": "varbinary",
          "primaryKey": false,
          "notNull": false,
          "note": ""
        }
      ],
      "note": "Metadatos de diagramas de SQL Server; no forma parte del modelo analítico."
    },
    {
      "name": "DIM_FECHA",
      "columns": [
        {
          "name": "SK_FECHA",
          "type": "int",
          "primaryKey": true,
          "notNull": false,
          "note": ""
        },
        {
          "name": "FECHA",
          "type": "date",
          "primaryKey": false,
          "notNull": false,
          "note": ""
        },
        {
          "name": "ANIO",
          "type": "int",
          "primaryKey": false,
          "notNull": false,
          "note": ""
        },
        {
          "name": "MES",
          "type": "int",
          "primaryKey": false,
          "notNull": false,
          "note": ""
        },
        {
          "name": "NOMBRE_MES",
          "type": "varchar",
          "primaryKey": false,
          "notNull": false,
          "note": ""
        },
        {
          "name": "TRIMESTRE",
          "type": "int",
          "primaryKey": false,
          "notNull": false,
          "note": ""
        },
        {
          "name": "SEMANA_ANIO",
          "type": "int",
          "primaryKey": false,
          "notNull": false,
          "note": ""
        },
        {
          "name": "DIA",
          "type": "int",
          "primaryKey": false,
          "notNull": false,
          "note": ""
        },
        {
          "name": "DIA_SEMANA_NUM",
          "type": "int",
          "primaryKey": false,
          "notNull": false,
          "note": ""
        },
        {
          "name": "DIA_SEMANA",
          "type": "varchar",
          "primaryKey": false,
          "notNull": false,
          "note": ""
        },
        {
          "name": "ES_FIN_DE_SEMANA",
          "type": "int",
          "primaryKey": false,
          "notNull": false,
          "note": ""
        },
        {
          "name": "ES_FERIADO_GT",
          "type": "int",
          "primaryKey": false,
          "notNull": false,
          "note": ""
        }
      ],
      "note": "Grano: una fila por fecha calendario; SK_FECHA usa el formato AAAAMMDD."
    },
    {
      "name": "DIM_CONVENIO",
      "columns": [
        {
          "name": "SK_CONVENIO",
          "type": "int",
          "primaryKey": true,
          "notNull": false,
          "note": ""
        },
        {
          "name": "CD_CONVENIO",
          "type": "int",
          "primaryKey": false,
          "notNull": false,
          "note": ""
        },
        {
          "name": "NM_CONVENIO",
          "type": "varchar",
          "primaryKey": false,
          "notNull": false,
          "note": ""
        },
        {
          "name": "TIPO_CONVENIO",
          "type": "varchar",
          "primaryKey": false,
          "notNull": false,
          "note": ""
        },
        {
          "name": "ES_PARTICULAR",
          "type": "int",
          "primaryKey": false,
          "notNull": false,
          "note": ""
        },
        {
          "name": "ES_SEGURO",
          "type": "int",
          "primaryKey": false,
          "notNull": false,
          "note": ""
        },
        {
          "name": "PAIS_ORIGEN",
          "type": "varchar",
          "primaryKey": false,
          "notNull": false,
          "note": ""
        },
        {
          "name": "ACTIVO",
          "type": "int",
          "primaryKey": false,
          "notNull": false,
          "note": ""
        }
      ],
      "note": "Grano: una fila por código de convenio CD_CONVENIO."
    },
    {
      "name": "FACT_FEL_DETALLE",
      "columns": [
        {
          "name": "ID_DETALLE",
          "type": "bigint",
          "primaryKey": true,
          "notNull": true,
          "note": "Grano: una fila por DteDetalle.IdDetalle."
        },
        {
          "name": "SK_FECHA_DTE",
          "type": "int",
          "primaryKey": false,
          "notNull": true,
          "note": ""
        },
        {
          "name": "ID_DTE",
          "type": "bigint",
          "primaryKey": false,
          "notNull": true,
          "note": ""
        },
        {
          "name": "LINEA",
          "type": "int",
          "primaryKey": false,
          "notNull": true,
          "note": ""
        },
        {
          "name": "SERIE_DTE",
          "type": "varchar(50)",
          "primaryKey": false,
          "notNull": false,
          "note": ""
        },
        {
          "name": "NUMERO_DTE",
          "type": "bigint",
          "primaryKey": false,
          "notNull": false,
          "note": ""
        },
        {
          "name": "DOCUMENTO",
          "type": "varchar(70)",
          "primaryKey": false,
          "notNull": false,
          "note": "SerieDte + guion + NumeroDte; se conserva para facilitar conciliación."
        },
        {
          "name": "UUID",
          "type": "varchar(50)",
          "primaryKey": false,
          "notNull": false,
          "note": ""
        },
        {
          "name": "FECHA_DTE",
          "type": "datetime",
          "primaryKey": false,
          "notNull": true,
          "note": ""
        },
        {
          "name": "ID_TIPO_DOCUMENTO",
          "type": "bigint",
          "primaryKey": false,
          "notNull": true,
          "note": ""
        },
        {
          "name": "ID_MONEDA",
          "type": "bigint",
          "primaryKey": false,
          "notNull": true,
          "note": "Se conserva para no sumar importes de monedas distintas; no tiene dimensión en este diseño."
        },
        {
          "name": "TIPO_CAMBIO",
          "type": "decimal(18,2)",
          "primaryKey": false,
          "notNull": false,
          "note": ""
        },
        {
          "name": "TIPO_FACTURA",
          "type": "varchar(10)",
          "primaryKey": false,
          "notNull": true,
          "note": "Etiqueta HCM o CHM de la consulta de origen."
        },
        {
          "name": "ORIGEN_ATENCION",
          "type": "varchar(100)",
          "primaryKey": false,
          "notNull": true,
          "note": "Etiqueta textual de la consulta; no implica relación con FACT_ATENCIONES."
        },
        {
          "name": "NM_CONVENIO",
          "type": "varchar(200)",
          "primaryKey": false,
          "notNull": true,
          "note": "Resultado del CASE basado en NitCliente; no es una FK a DIM_CONVENIO."
        },
        {
          "name": "ESTABLECIMIENTO_SAT",
          "type": "varchar(100)",
          "primaryKey": false,
          "notNull": true,
          "note": ""
        },
        {
          "name": "CLIENTE",
          "type": "varchar(200)",
          "primaryKey": false,
          "notNull": false,
          "note": ""
        },
        {
          "name": "NIT_CLIENTE",
          "type": "varchar(50)",
          "primaryKey": false,
          "notNull": false,
          "note": ""
        },
        {
          "name": "DS_GRU_FAT",
          "type": "varchar(max)",
          "primaryKey": false,
          "notNull": true,
          "note": "Proviene de DteDetalle.Descripcion; no se asume que sea GRU_FAT de Oracle."
        },
        {
          "name": "SUBTOTAL",
          "type": "decimal(18,2)",
          "primaryKey": false,
          "notNull": true,
          "note": "Importe según la regla de signo de la consulta entregada."
        },
        {
          "name": "MONTO_SIN_IMPUESTO",
          "type": "decimal(18,2)",
          "primaryKey": false,
          "notNull": true,
          "note": "Importe según la regla de signo de la consulta entregada."
        },
        {
          "name": "SUBTOTAL_ORIGEN",
          "type": "decimal(18,2)",
          "primaryKey": false,
          "notNull": true,
          "note": ""
        },
        {
          "name": "MONTO_SIN_IMPUESTO_ORIGEN",
          "type": "decimal(18,2)",
          "primaryKey": false,
          "notNull": true,
          "note": ""
        },
        {
          "name": "ID_CARGA",
          "type": "bigint",
          "primaryKey": false,
          "notNull": true,
          "note": "Identificador de auditoría ETL; no tiene FK en este modelo."
        },
        {
          "name": "FECHA_CARGA",
          "type": "datetime",
          "primaryKey": false,
          "notNull": true,
          "note": ""
        }
      ],
      "note": "Hecho independiente de FACT_ATENCIONES. Solo se cargan documentos vigentes (FechaAnulacion IS NULL); si uno se anula después, la sincronización debe retirar sus detalles. Los importes firmados siguen la consulta original: el tipo 3 invierte signo en HCM, pero no en CHM."
    }
  ],
  "refs": [
    {
      "fromTable": "FACT_ATENCIONES",
      "fromColumn": "SK_HORA_ATE",
      "toTable": "DIM_HORA",
      "toColumn": "SK_HORA"
    },
    {
      "fromTable": "FACT_ATENCIONES",
      "fromColumn": "SK_PACIENTE",
      "toTable": "DIM_PACIENTE",
      "toColumn": "SK_PACIENTE"
    },
    {
      "fromTable": "FACT_ATENCIONES",
      "fromColumn": "SK_SERVICIO",
      "toTable": "DIM_SERVICIO",
      "toColumn": "SK_SERVICIO"
    },
    {
      "fromTable": "FACT_ATENCIONES",
      "fromColumn": "SK_FECHA_ATE",
      "toTable": "DIM_FECHA",
      "toColumn": "SK_FECHA"
    },
    {
      "fromTable": "FACT_ATENCIONES",
      "fromColumn": "SK_FECHA_ALTA",
      "toTable": "DIM_FECHA",
      "toColumn": "SK_FECHA"
    },
    {
      "fromTable": "FACT_ATENCIONES",
      "fromColumn": "SK_CONVENIO",
      "toTable": "DIM_CONVENIO",
      "toColumn": "SK_CONVENIO"
    },
    {
      "fromTable": "FACT_FEL_DETALLE",
      "fromColumn": "SK_FECHA_DTE",
      "toTable": "DIM_FECHA",
      "toColumn": "SK_FECHA"
    }
  ]
};
