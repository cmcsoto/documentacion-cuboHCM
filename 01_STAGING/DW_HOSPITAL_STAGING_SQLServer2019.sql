/*
================================================================================
HOSPITAL DATA WAREHOUSE - STAGING
SQL Server 2019
Arquitectura: LANDING (RAW) + STG (tipado/validado) + CTL (auditoria)
Origen inicial: CSV exportado desde Oracle 12c mediante DBeaver
Destino: SQL Server 2019 en Docker

IMPORTANTE:
1. Ejecutar conectado a la base DW_HOSPITAL_STAGING.
2. El script NO elimina datos ni objetos existentes.
3. RAW conserva los valores del CSV como texto para no perder el dato original.
4. STG conserva una fila vigente por sistema de origen + CD_ATENDIMENTO.
5. La carga incremental se implementa con UPDATE + INSERT (no MERGE).
================================================================================
*/

USE [DW_HOSPITAL_STAGING];
GO

SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

/*==============================================================================
  0. ESQUEMAS
==============================================================================*/
IF SCHEMA_ID(N'landing') IS NULL EXEC(N'CREATE SCHEMA landing AUTHORIZATION dbo;');
IF SCHEMA_ID(N'stg')     IS NULL EXEC(N'CREATE SCHEMA stg AUTHORIZATION dbo;');
IF SCHEMA_ID(N'ctl')     IS NULL EXEC(N'CREATE SCHEMA ctl AUTHORIZATION dbo;');
GO

/*==============================================================================
  1. CONTROL DE EJECUCIONES / LOTES
==============================================================================*/
IF OBJECT_ID(N'ctl.ETL_CARGAS', N'U') IS NULL
BEGIN
    CREATE TABLE ctl.ETL_CARGAS
    (
        ID_CARGA              BIGINT IDENTITY(1,1) NOT NULL,
        COD_PROCESO           VARCHAR(100) NOT NULL,
        SISTEMA_ORIGEN        VARCHAR(50)  NOT NULL CONSTRAINT DF_ETL_CARGAS_ORIGEN DEFAULT ('ORACLE_MV'),
        TIPO_ORIGEN           VARCHAR(20)  NOT NULL CONSTRAINT DF_ETL_CARGAS_TIPO DEFAULT ('CSV'),
        NOMBRE_ARCHIVO        NVARCHAR(260) NULL,
        RUTA_ARCHIVO          NVARCHAR(1000) NULL,
        HASH_ARCHIVO          VARBINARY(32) NULL,
        FECHA_INICIO          DATETIME2(3) NOT NULL CONSTRAINT DF_ETL_CARGAS_INICIO DEFAULT (SYSUTCDATETIME()),
        FECHA_FIN             DATETIME2(3) NULL,
        ESTADO                VARCHAR(20) NOT NULL CONSTRAINT DF_ETL_CARGAS_ESTADO DEFAULT ('INICIADA'),
        FILAS_LEIDAS          BIGINT NOT NULL CONSTRAINT DF_ETL_CARGAS_LEIDAS DEFAULT (0),
        FILAS_RAW             BIGINT NOT NULL CONSTRAINT DF_ETL_CARGAS_RAW DEFAULT (0),
        FILAS_VALIDAS         BIGINT NOT NULL CONSTRAINT DF_ETL_CARGAS_VALIDAS DEFAULT (0),
        FILAS_INSERTADAS      BIGINT NOT NULL CONSTRAINT DF_ETL_CARGAS_INSERTADAS DEFAULT (0),
        FILAS_ACTUALIZADAS    BIGINT NOT NULL CONSTRAINT DF_ETL_CARGAS_ACTUALIZADAS DEFAULT (0),
        FILAS_RECHAZADAS      BIGINT NOT NULL CONSTRAINT DF_ETL_CARGAS_RECHAZADAS DEFAULT (0),
        MENSAJE                NVARCHAR(2000) NULL,
        USUARIO_EJECUCION     SYSNAME NOT NULL CONSTRAINT DF_ETL_CARGAS_USUARIO DEFAULT (SUSER_SNAME()),
        HOST_EJECUCION        NVARCHAR(128) NULL CONSTRAINT DF_ETL_CARGAS_HOST DEFAULT (HOST_NAME()),
        CONSTRAINT PK_ETL_CARGAS PRIMARY KEY CLUSTERED (ID_CARGA),
        CONSTRAINT CK_ETL_CARGAS_ESTADO CHECK
            (ESTADO IN ('INICIADA','CARGANDO_RAW','RAW_OK','VALIDANDO','STG_OK','ERROR','CANCELADA')),
        CONSTRAINT CK_ETL_CARGAS_TIPO CHECK (TIPO_ORIGEN IN ('CSV','ORACLE','SQLSERVER','EXCEL','API','OTRO'))
    );
END;
GO

IF OBJECT_ID(N'ctl.ETL_LOG_DETALLE', N'U') IS NULL
BEGIN
    CREATE TABLE ctl.ETL_LOG_DETALLE
    (
        ID_LOG          BIGINT IDENTITY(1,1) NOT NULL,
        ID_CARGA        BIGINT NULL,
        PAQUETE         NVARCHAR(250) NOT NULL,
        TAREA           NVARCHAR(250) NULL,
        NIVEL           VARCHAR(15) NOT NULL,
        FECHA_EVENTO    DATETIME2(3) NOT NULL CONSTRAINT DF_ETL_LOG_FECHA DEFAULT (SYSUTCDATETIME()),
        MENSAJE         NVARCHAR(4000) NOT NULL,
        DETALLE         NVARCHAR(MAX) NULL,
        CONSTRAINT PK_ETL_LOG_DETALLE PRIMARY KEY CLUSTERED (ID_LOG),
        CONSTRAINT FK_ETL_LOG_CARGAS FOREIGN KEY (ID_CARGA) REFERENCES ctl.ETL_CARGAS(ID_CARGA),
        CONSTRAINT CK_ETL_LOG_NIVEL CHECK (NIVEL IN ('INFO','WARN','ERROR','DEBUG'))
    );
END;
GO

IF OBJECT_ID(N'ctl.ETL_ERRORES', N'U') IS NULL
BEGIN
    CREATE TABLE ctl.ETL_ERRORES
    (
        ID_ERROR        BIGINT IDENTITY(1,1) NOT NULL,
        ID_CARGA        BIGINT NOT NULL,
        ENTIDAD         VARCHAR(100) NOT NULL,
        NUMERO_FILA     BIGINT NULL,
        CLAVE_NEGOCIO   NVARCHAR(200) NULL,
        COLUMNA         SYSNAME NULL,
        VALOR_ORIGEN    NVARCHAR(4000) NULL,
        COD_ERROR       VARCHAR(50) NOT NULL,
        MENSAJE_ERROR   NVARCHAR(2000) NOT NULL,
        FECHA_ERROR     DATETIME2(3) NOT NULL CONSTRAINT DF_ETL_ERRORES_FECHA DEFAULT (SYSUTCDATETIME()),
        CONSTRAINT PK_ETL_ERRORES PRIMARY KEY CLUSTERED (ID_ERROR),
        CONSTRAINT FK_ETL_ERRORES_CARGAS FOREIGN KEY (ID_CARGA) REFERENCES ctl.ETL_CARGAS(ID_CARGA)
    );
END;
GO

/*==============================================================================
  2. LANDING / RAW
  Una fila por fila física recibida. Todas las columnas de negocio son texto.
  El orden y los nombres corresponden al CSV compartido por el usuario.
==============================================================================*/
IF OBJECT_ID(N'landing.RAW_ATENCIONES', N'U') IS NULL
BEGIN
    CREATE TABLE landing.RAW_ATENCIONES
    (
        ID_RAW              BIGINT IDENTITY(1,1) NOT NULL,
        ID_CARGA            BIGINT NOT NULL,
        NUMERO_FILA         BIGINT NOT NULL,

        CD_ATENDIMENTO      NVARCHAR(4000) NULL,
        CD_PACIENTE         NVARCHAR(4000) NULL,
        NM_PACIENTE         NVARCHAR(4000) NULL,
        DT_ATENDIMENTO      NVARCHAR(4000) NULL,
        HR_ATENDIMENTO      NVARCHAR(4000) NULL,
        DT_ALTA             NVARCHAR(4000) NULL,
        HR_ALTA2            NVARCHAR(4000) NULL,
        CD_CONVENIO         NVARCHAR(4000) NULL,
        NM_CONVENIO         NVARCHAR(4000) NULL,
        CD_ORI_ATE          NVARCHAR(4000) NULL,
        DS_ORI_ATE          NVARCHAR(4000) NULL,
        VL_DESCONTO         NVARCHAR(4000) NULL,
        VL_CUENTA_FAT       NVARCHAR(4000) NULL,
        VL_HOSPITAL         NVARCHAR(4000) NULL,
        VL_FACTURA          NVARCHAR(4000) NULL,
        VL_AJENOS           NVARCHAR(4000) NULL,
        VL_DUPLICATA        NVARCHAR(4000) NULL,
        VL_RECEBIDO         NVARCHAR(4000) NULL,
        VL_SALDO            NVARCHAR(4000) NULL,

        FECHA_RECEPCION     DATETIME2(3) NOT NULL CONSTRAINT DF_RAW_ATENCIONES_FECHA DEFAULT (SYSUTCDATETIME()),
        NOMBRE_ARCHIVO      NVARCHAR(260) NULL,
        CONSTRAINT PK_RAW_ATENCIONES PRIMARY KEY CLUSTERED (ID_RAW),
        CONSTRAINT FK_RAW_ATENCIONES_CARGAS FOREIGN KEY (ID_CARGA) REFERENCES ctl.ETL_CARGAS(ID_CARGA),
        CONSTRAINT UQ_RAW_ATENCIONES_CARGA_FILA UNIQUE (ID_CARGA, NUMERO_FILA)
    );
END;
GO

/*==============================================================================
  3. STAGING TIPADO
  Una fila vigente por SISTEMA_ORIGEN + CD_ATENDIMENTO.
  Se conserva NM_PACIENTE aunque DIM_PACIENTE se incorpore en una fase posterior.
==============================================================================*/
IF OBJECT_ID(N'stg.STG_ATENCIONES', N'U') IS NULL
BEGIN
    CREATE TABLE stg.STG_ATENCIONES
    (
        ID_STG                  BIGINT IDENTITY(1,1) NOT NULL,
        SISTEMA_ORIGEN          VARCHAR(50) NOT NULL CONSTRAINT DF_STG_ATE_ORIGEN DEFAULT ('ORACLE_MV'),

        CD_ATENDIMENTO          BIGINT NOT NULL,
        CD_PACIENTE             BIGINT NULL,
        NM_PACIENTE             NVARCHAR(300) NULL,

        DT_ATENDIMENTO          DATE NOT NULL,
        HR_ATENDIMENTO          DATETIME2(0) NOT NULL,
        DT_ALTA                 DATE NULL,
        HR_ALTA2                DATETIME2(0) NULL,

        CD_CONVENIO             BIGINT NOT NULL,
        NM_CONVENIO             NVARCHAR(200) NOT NULL,
        CD_ORI_ATE              BIGINT NOT NULL,
        DS_ORI_ATE              NVARCHAR(200) NOT NULL,

        VL_DESCONTO             DECIMAL(18,2) NOT NULL,
        VL_CUENTA_FAT           DECIMAL(18,2) NOT NULL,
        VL_HOSPITAL             DECIMAL(18,2) NOT NULL,
        VL_FACTURA              DECIMAL(18,2) NOT NULL,
        VL_AJENOS               DECIMAL(18,2) NOT NULL,
        VL_DUPLICATA            DECIMAL(18,2) NOT NULL,
        VL_RECEBIDO             DECIMAL(18,2) NOT NULL,
        VL_SALDO                DECIMAL(18,2) NOT NULL,

        DURACION_HORAS          DECIMAL(10,2) NULL,
        FLAG_SALDO_NEGATIVO     BIT NOT NULL,
        FLAG_DISCREPANCIA       BIT NOT NULL,
        FLAG_OUTLIER_TIEMPO     BIT NOT NULL,

        HASH_REGISTRO           VARBINARY(32) NULL,
        ID_CARGA_ULTIMA         BIGINT NOT NULL,
        FECHA_PRIMERA_CARGA     DATETIME2(3) NOT NULL CONSTRAINT DF_STG_ATE_PRIMERA DEFAULT (SYSUTCDATETIME()),
        FECHA_ULTIMA_ACT        DATETIME2(3) NOT NULL CONSTRAINT DF_STG_ATE_ULTIMA DEFAULT (SYSUTCDATETIME()),
        CONSTRAINT PK_STG_ATENCIONES PRIMARY KEY CLUSTERED (ID_STG),
        CONSTRAINT UQ_STG_ATENCIONES_NEGOCIO UNIQUE (SISTEMA_ORIGEN, CD_ATENDIMENTO),
        CONSTRAINT FK_STG_ATENCIONES_CARGA FOREIGN KEY (ID_CARGA_ULTIMA) REFERENCES ctl.ETL_CARGAS(ID_CARGA),
        -- Se permite duración negativa para conservar y marcar anomalías con FLAG_OUTLIER_TIEMPO.
        CONSTRAINT CK_STG_ATE_IMPORTES CHECK
        (
            VL_DESCONTO >= 0 AND VL_CUENTA_FAT >= 0 AND VL_HOSPITAL >= 0
            AND VL_FACTURA >= 0 AND VL_AJENOS >= 0
            AND VL_DUPLICATA >= 0 AND VL_RECEBIDO >= 0
        )
    );
END;
GO

/*==============================================================================
  4. ÍNDICES DE APOYO
==============================================================================*/
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE object_id = OBJECT_ID(N'landing.RAW_ATENCIONES') AND name = N'IX_RAW_ATENCIONES_ID_CARGA')
    CREATE INDEX IX_RAW_ATENCIONES_ID_CARGA ON landing.RAW_ATENCIONES(ID_CARGA) INCLUDE (NUMERO_FILA, CD_ATENDIMENTO);
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE object_id = OBJECT_ID(N'stg.STG_ATENCIONES') AND name = N'IX_STG_ATENCIONES_FECHA')
    CREATE INDEX IX_STG_ATENCIONES_FECHA ON stg.STG_ATENCIONES(DT_ATENDIMENTO) INCLUDE (CD_CONVENIO, CD_ORI_ATE, VL_CUENTA_FAT, VL_FACTURA, VL_RECEBIDO);
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE object_id = OBJECT_ID(N'stg.STG_ATENCIONES') AND name = N'IX_STG_ATENCIONES_CONVENIO')
    CREATE INDEX IX_STG_ATENCIONES_CONVENIO ON stg.STG_ATENCIONES(CD_CONVENIO, DT_ATENDIMENTO);
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE object_id = OBJECT_ID(N'ctl.ETL_ERRORES') AND name = N'IX_ETL_ERRORES_CARGA')
    CREATE INDEX IX_ETL_ERRORES_CARGA ON ctl.ETL_ERRORES(ID_CARGA, ENTIDAD);
GO

/*==============================================================================
  5. PROCEDIMIENTO DE VALIDACION + UPSERT INCREMENTAL DESDE RAW
  - Convierte fechas con estilo 121 (yyyy-mm-dd hh:mi:ss.mmm).
  - Convierte importes con punto decimal.
  - Rechaza filas con campos obligatorios inválidos.
  - Calcula duración e indicadores de calidad.
  - Actualiza si cambió el registro; inserta si es nuevo.
  - No utiliza MERGE.
  NOTA: ejecutar después de cargar landing.RAW_ATENCIONES para el ID_CARGA.
==============================================================================*/
CREATE OR ALTER PROCEDURE stg.usp_ProcesarAtencionesDesdeRaw
    @ID_CARGA BIGINT,
    @SISTEMA_ORIGEN VARCHAR(50) = 'ORACLE_MV'
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    IF NOT EXISTS (SELECT 1 FROM ctl.ETL_CARGAS WHERE ID_CARGA = @ID_CARGA)
        THROW 51001, 'El ID_CARGA indicado no existe en ctl.ETL_CARGAS.', 1;

    DECLARE @Ahora DATETIME2(3) = SYSUTCDATETIME();

    UPDATE ctl.ETL_CARGAS
       SET ESTADO = 'VALIDANDO'
     WHERE ID_CARGA = @ID_CARGA;

    /* Elimina errores de validación previos de esta entidad/lote para permitir reintento. */
    DELETE FROM ctl.ETL_ERRORES
     WHERE ID_CARGA = @ID_CARGA
       AND ENTIDAD = 'ATENCIONES';

    CREATE TABLE #Convertidos
    (
        ID_RAW BIGINT NOT NULL,
        NUMERO_FILA BIGINT NOT NULL,
        CD_ATENDIMENTO BIGINT NULL,
        CD_PACIENTE BIGINT NULL,
        NM_PACIENTE NVARCHAR(300) NULL,
        DT_ATENDIMENTO DATE NULL,
        HR_ATENDIMENTO DATETIME2(0) NULL,
        DT_ALTA DATE NULL,
        HR_ALTA2 DATETIME2(0) NULL,
        CD_CONVENIO BIGINT NULL,
        NM_CONVENIO NVARCHAR(200) NULL,
        CD_ORI_ATE BIGINT NULL,
        DS_ORI_ATE NVARCHAR(200) NULL,
        VL_DESCONTO DECIMAL(18,2) NULL,
        VL_CUENTA_FAT DECIMAL(18,2) NULL,
        VL_HOSPITAL DECIMAL(18,2) NULL,
        VL_FACTURA DECIMAL(18,2) NULL,
        VL_AJENOS DECIMAL(18,2) NULL,
        VL_DUPLICATA DECIMAL(18,2) NULL,
        VL_RECEBIDO DECIMAL(18,2) NULL,
        VL_SALDO DECIMAL(18,2) NULL
    );

    INSERT INTO #Convertidos
    SELECT
        R.ID_RAW,
        R.NUMERO_FILA,
        TRY_CONVERT(BIGINT, NULLIF(LTRIM(RTRIM(R.CD_ATENDIMENTO)), N'')),
        TRY_CONVERT(BIGINT, NULLIF(LTRIM(RTRIM(R.CD_PACIENTE)), N'')),
        NULLIF(LTRIM(RTRIM(R.NM_PACIENTE)), N''),
        COALESCE(
            TRY_CONVERT(DATE, NULLIF(LTRIM(RTRIM(R.DT_ATENDIMENTO)), N''), 121),
            TRY_CONVERT(DATE, NULLIF(LTRIM(RTRIM(R.DT_ATENDIMENTO)), N''), 23)
        ),
        TRY_CONVERT(DATETIME2(0), NULLIF(LTRIM(RTRIM(R.HR_ATENDIMENTO)), N''), 121),
        COALESCE(
            TRY_CONVERT(DATE, NULLIF(LTRIM(RTRIM(R.DT_ALTA)), N''), 121),
            TRY_CONVERT(DATE, NULLIF(LTRIM(RTRIM(R.DT_ALTA)), N''), 23)
        ),
        TRY_CONVERT(DATETIME2(0), NULLIF(LTRIM(RTRIM(R.HR_ALTA2)), N''), 121),
        TRY_CONVERT(BIGINT, NULLIF(LTRIM(RTRIM(R.CD_CONVENIO)), N'')),
        NULLIF(LTRIM(RTRIM(R.NM_CONVENIO)), N''),
        TRY_CONVERT(BIGINT, NULLIF(LTRIM(RTRIM(R.CD_ORI_ATE)), N'')),
        NULLIF(LTRIM(RTRIM(R.DS_ORI_ATE)), N''),
        TRY_CONVERT(DECIMAL(18,2), REPLACE(NULLIF(LTRIM(RTRIM(R.VL_DESCONTO)), N''), N',', N'.')),
        TRY_CONVERT(DECIMAL(18,2), REPLACE(NULLIF(LTRIM(RTRIM(R.VL_CUENTA_FAT)), N''), N',', N'.')),
        TRY_CONVERT(DECIMAL(18,2), REPLACE(NULLIF(LTRIM(RTRIM(R.VL_HOSPITAL)), N''), N',', N'.')),
        TRY_CONVERT(DECIMAL(18,2), REPLACE(NULLIF(LTRIM(RTRIM(R.VL_FACTURA)), N''), N',', N'.')),
        TRY_CONVERT(DECIMAL(18,2), REPLACE(NULLIF(LTRIM(RTRIM(R.VL_AJENOS)), N''), N',', N'.')),
        TRY_CONVERT(DECIMAL(18,2), REPLACE(NULLIF(LTRIM(RTRIM(R.VL_DUPLICATA)), N''), N',', N'.')),
        TRY_CONVERT(DECIMAL(18,2), REPLACE(NULLIF(LTRIM(RTRIM(R.VL_RECEBIDO)), N''), N',', N'.')),
        TRY_CONVERT(DECIMAL(18,2), REPLACE(NULLIF(LTRIM(RTRIM(R.VL_SALDO)), N''), N',', N'.'))
    FROM landing.RAW_ATENCIONES AS R
    WHERE R.ID_CARGA = @ID_CARGA;

    /* Registrar filas inválidas. Una fila puede generar varios errores de columna. */
    INSERT INTO ctl.ETL_ERRORES
        (ID_CARGA, ENTIDAD, NUMERO_FILA, CLAVE_NEGOCIO, COLUMNA, VALOR_ORIGEN, COD_ERROR, MENSAJE_ERROR)
    SELECT @ID_CARGA, 'ATENCIONES', C.NUMERO_FILA, R.CD_ATENDIMENTO, V.COLUMNA,
           V.VALOR, 'VALOR_INVALIDO', V.MENSAJE
    FROM #Convertidos C
    INNER JOIN landing.RAW_ATENCIONES R ON R.ID_RAW = C.ID_RAW
    CROSS APPLY
    (
        VALUES
        ('CD_ATENDIMENTO', R.CD_ATENDIMENTO, CASE WHEN C.CD_ATENDIMENTO IS NULL THEN N'CD_ATENDIMENTO es obligatorio o no es numérico.' END),
        ('DT_ATENDIMENTO', R.DT_ATENDIMENTO, CASE WHEN C.DT_ATENDIMENTO IS NULL THEN N'DT_ATENDIMENTO es obligatorio o tiene formato inválido.' END),
        ('HR_ATENDIMENTO', R.HR_ATENDIMENTO, CASE WHEN C.HR_ATENDIMENTO IS NULL THEN N'HR_ATENDIMENTO es obligatorio o tiene formato inválido.' END),
        ('CD_CONVENIO', R.CD_CONVENIO, CASE WHEN C.CD_CONVENIO IS NULL THEN N'CD_CONVENIO es obligatorio o no es numérico.' END),
        ('NM_CONVENIO', R.NM_CONVENIO, CASE WHEN C.NM_CONVENIO IS NULL THEN N'NM_CONVENIO es obligatorio.' END),
        ('CD_ORI_ATE', R.CD_ORI_ATE, CASE WHEN C.CD_ORI_ATE IS NULL THEN N'CD_ORI_ATE es obligatorio o no es numérico.' END),
        ('DS_ORI_ATE', R.DS_ORI_ATE, CASE WHEN C.DS_ORI_ATE IS NULL THEN N'DS_ORI_ATE es obligatorio.' END),
        ('VL_DESCONTO', R.VL_DESCONTO, CASE WHEN C.VL_DESCONTO IS NULL THEN N'VL_DESCONTO es obligatorio o no es decimal.' END),
        ('VL_CUENTA_FAT', R.VL_CUENTA_FAT, CASE WHEN C.VL_CUENTA_FAT IS NULL THEN N'VL_CUENTA_FAT es obligatorio o no es decimal.' END),
        ('VL_HOSPITAL', R.VL_HOSPITAL, CASE WHEN C.VL_HOSPITAL IS NULL THEN N'VL_HOSPITAL es obligatorio o no es decimal.' END),
        ('VL_FACTURA', R.VL_FACTURA, CASE WHEN C.VL_FACTURA IS NULL THEN N'VL_FACTURA es obligatorio o no es decimal.' END),
        ('VL_AJENOS', R.VL_AJENOS, CASE WHEN C.VL_AJENOS IS NULL THEN N'VL_AJENOS es obligatorio o no es decimal.' END),
        ('VL_DUPLICATA', R.VL_DUPLICATA, CASE WHEN C.VL_DUPLICATA IS NULL THEN N'VL_DUPLICATA es obligatorio o no es decimal.' END),
        ('VL_RECEBIDO', R.VL_RECEBIDO, CASE WHEN C.VL_RECEBIDO IS NULL THEN N'VL_RECEBIDO es obligatorio o no es decimal.' END),
        ('VL_SALDO', R.VL_SALDO, CASE WHEN C.VL_SALDO IS NULL THEN N'VL_SALDO es obligatorio o no es decimal.' END),
        ('HR_ALTA2', R.HR_ALTA2, CASE WHEN NULLIF(LTRIM(RTRIM(R.HR_ALTA2)), N'') IS NOT NULL AND C.HR_ALTA2 IS NULL THEN N'HR_ALTA2 tiene formato inválido.' END)
    ) V(COLUMNA, VALOR, MENSAJE)
    WHERE V.MENSAJE IS NOT NULL;

    /* DT_ALTA puede venir vacía en atenciones sin alta; si viene informada debe convertirse. */
    INSERT INTO ctl.ETL_ERRORES
        (ID_CARGA, ENTIDAD, NUMERO_FILA, CLAVE_NEGOCIO, COLUMNA, VALOR_ORIGEN, COD_ERROR, MENSAJE_ERROR)
    SELECT @ID_CARGA, 'ATENCIONES', C.NUMERO_FILA, R.CD_ATENDIMENTO,
           'DT_ALTA', R.DT_ALTA, 'FECHA_INVALIDA', N'DT_ALTA tiene valor, pero no se pudo convertir.'
    FROM #Convertidos C
    INNER JOIN landing.RAW_ATENCIONES R ON R.ID_RAW = C.ID_RAW
    WHERE NULLIF(LTRIM(RTRIM(R.DT_ALTA)), N'') IS NOT NULL
      AND C.DT_ALTA IS NULL;

    /* Los registros con errores no pasan a STG. */
    CREATE TABLE #Validos
    (
        ID_RAW BIGINT NOT NULL,
        NUMERO_FILA BIGINT NOT NULL,
        CD_ATENDIMENTO BIGINT NOT NULL,
        CD_PACIENTE BIGINT NULL,
        NM_PACIENTE NVARCHAR(300) NULL,
        DT_ATENDIMENTO DATE NOT NULL,
        HR_ATENDIMENTO DATETIME2(0) NOT NULL,
        DT_ALTA DATE NULL,
        HR_ALTA2 DATETIME2(0) NULL,
        CD_CONVENIO BIGINT NOT NULL,
        NM_CONVENIO NVARCHAR(200) NOT NULL,
        CD_ORI_ATE BIGINT NOT NULL,
        DS_ORI_ATE NVARCHAR(200) NOT NULL,
        VL_DESCONTO DECIMAL(18,2) NOT NULL,
        VL_CUENTA_FAT DECIMAL(18,2) NOT NULL,
        VL_HOSPITAL DECIMAL(18,2) NOT NULL,
        VL_FACTURA DECIMAL(18,2) NOT NULL,
        VL_AJENOS DECIMAL(18,2) NOT NULL,
        VL_DUPLICATA DECIMAL(18,2) NOT NULL,
        VL_RECEBIDO DECIMAL(18,2) NOT NULL,
        VL_SALDO DECIMAL(18,2) NOT NULL,
        HASH_REGISTRO VARBINARY(32) NULL
    );

    INSERT INTO #Validos
    SELECT
        C.ID_RAW, C.NUMERO_FILA, C.CD_ATENDIMENTO, C.CD_PACIENTE, C.NM_PACIENTE,
        C.DT_ATENDIMENTO, C.HR_ATENDIMENTO, C.DT_ALTA, C.HR_ALTA2,
        C.CD_CONVENIO, C.NM_CONVENIO, C.CD_ORI_ATE, C.DS_ORI_ATE,
        C.VL_DESCONTO, C.VL_CUENTA_FAT, C.VL_HOSPITAL, C.VL_FACTURA,
        C.VL_AJENOS, C.VL_DUPLICATA, C.VL_RECEBIDO, C.VL_SALDO,
        HASHBYTES('SHA2_256', CONCAT(
            C.CD_ATENDIMENTO, '|', C.CD_PACIENTE, '|', C.NM_PACIENTE, '|',
            CONVERT(VARCHAR(10), C.DT_ATENDIMENTO, 23), '|',
            CONVERT(VARCHAR(19), C.HR_ATENDIMENTO, 120), '|',
            COALESCE(CONVERT(VARCHAR(10), C.DT_ALTA, 23), ''), '|',
            COALESCE(CONVERT(VARCHAR(19), C.HR_ALTA2, 120), ''), '|',
            C.CD_CONVENIO, '|', C.NM_CONVENIO, '|', C.CD_ORI_ATE, '|', C.DS_ORI_ATE, '|',
            C.VL_DESCONTO, '|', C.VL_CUENTA_FAT, '|', C.VL_HOSPITAL, '|',
            C.VL_FACTURA, '|', C.VL_AJENOS, '|', C.VL_DUPLICATA, '|',
            C.VL_RECEBIDO, '|', C.VL_SALDO
        ))
    FROM #Convertidos C
    WHERE NOT EXISTS
    (
        SELECT 1
        FROM ctl.ETL_ERRORES E
        WHERE E.ID_CARGA = @ID_CARGA
          AND E.ENTIDAD = 'ATENCIONES'
          AND E.NUMERO_FILA = C.NUMERO_FILA
    );

    /* Evitar dos filas de la misma atención dentro del mismo lote:
       se conserva la fila de mayor NUMERO_FILA y se registra el resto como duplicado. */
    ;WITH D AS
    (
        SELECT *, ROW_NUMBER() OVER (PARTITION BY CD_ATENDIMENTO ORDER BY NUMERO_FILA DESC) AS RN
        FROM #Validos
    )
    INSERT INTO ctl.ETL_ERRORES
        (ID_CARGA, ENTIDAD, NUMERO_FILA, CLAVE_NEGOCIO, COD_ERROR, MENSAJE_ERROR)
    SELECT @ID_CARGA, 'ATENCIONES', NUMERO_FILA, CONVERT(NVARCHAR(200), CD_ATENDIMENTO),
           'DUPLICADO_LOTE', N'CD_ATENDIMENTO duplicado dentro del mismo lote; se conserva la fila con mayor NUMERO_FILA.'
    FROM D
    WHERE RN > 1;

    DELETE V
    FROM #Validos V
    WHERE EXISTS
    (
        SELECT 1
        FROM ctl.ETL_ERRORES E
        WHERE E.ID_CARGA = @ID_CARGA
          AND E.ENTIDAD = 'ATENCIONES'
          AND E.NUMERO_FILA = V.NUMERO_FILA
          AND E.COD_ERROR = 'DUPLICADO_LOTE'
    );

    DECLARE @Actualizadas BIGINT = 0, @Insertadas BIGINT = 0, @Validas BIGINT = 0, @Rechazadas BIGINT = 0;

    SELECT @Validas = COUNT_BIG(*) FROM #Validos;
    SELECT @Rechazadas = COUNT_BIG(DISTINCT NUMERO_FILA)
    FROM ctl.ETL_ERRORES
    WHERE ID_CARGA = @ID_CARGA AND ENTIDAD = 'ATENCIONES';

    BEGIN TRY
        BEGIN TRANSACTION;

        /* UPDATE: actualiza solamente cuando el contenido cambió. */
        UPDATE T
           SET T.CD_PACIENTE = V.CD_PACIENTE,
               T.NM_PACIENTE = V.NM_PACIENTE,
               T.DT_ATENDIMENTO = V.DT_ATENDIMENTO,
               T.HR_ATENDIMENTO = V.HR_ATENDIMENTO,
               T.DT_ALTA = V.DT_ALTA,
               T.HR_ALTA2 = V.HR_ALTA2,
               T.CD_CONVENIO = V.CD_CONVENIO,
               T.NM_CONVENIO = V.NM_CONVENIO,
               T.CD_ORI_ATE = V.CD_ORI_ATE,
               T.DS_ORI_ATE = V.DS_ORI_ATE,
               T.VL_DESCONTO = V.VL_DESCONTO,
               T.VL_CUENTA_FAT = V.VL_CUENTA_FAT,
               T.VL_HOSPITAL = V.VL_HOSPITAL,
               T.VL_FACTURA = V.VL_FACTURA,
               T.VL_AJENOS = V.VL_AJENOS,
               T.VL_DUPLICATA = V.VL_DUPLICATA,
               T.VL_RECEBIDO = V.VL_RECEBIDO,
               T.VL_SALDO = V.VL_SALDO,
               T.DURACION_HORAS = CASE WHEN V.HR_ALTA2 IS NULL THEN NULL
                                      ELSE CONVERT(DECIMAL(10,2), DATEDIFF(SECOND, V.HR_ATENDIMENTO, V.HR_ALTA2) / 3600.0) END,
               T.FLAG_SALDO_NEGATIVO = CASE WHEN V.VL_SALDO < 0 THEN 1 ELSE 0 END,
               T.FLAG_DISCREPANCIA = CASE WHEN ABS(V.VL_CUENTA_FAT - (V.VL_HOSPITAL + V.VL_AJENOS)) > 0.01 THEN 1 ELSE 0 END,
               T.FLAG_OUTLIER_TIEMPO = CASE WHEN V.HR_ALTA2 IS NOT NULL
                                                  AND (DATEDIFF(SECOND, V.HR_ATENDIMENTO, V.HR_ALTA2) < 0
                                                       OR DATEDIFF(SECOND, V.HR_ATENDIMENTO, V.HR_ALTA2) > 720 * 3600)
                                             THEN 1 ELSE 0 END,
               T.HASH_REGISTRO = V.HASH_REGISTRO,
               T.ID_CARGA_ULTIMA = @ID_CARGA,
               T.FECHA_ULTIMA_ACT = @Ahora
        FROM stg.STG_ATENCIONES T
        INNER JOIN #Validos V
            ON T.SISTEMA_ORIGEN = @SISTEMA_ORIGEN
           AND T.CD_ATENDIMENTO = V.CD_ATENDIMENTO
        WHERE ISNULL(T.HASH_REGISTRO, 0x) <> ISNULL(V.HASH_REGISTRO, 0x);

        SET @Actualizadas = @@ROWCOUNT;

        /* INSERT: nuevas claves de negocio. UPDLOCK/HOLDLOCK evita carrera concurrente. */
        INSERT INTO stg.STG_ATENCIONES
        (
            SISTEMA_ORIGEN, CD_ATENDIMENTO, CD_PACIENTE, NM_PACIENTE,
            DT_ATENDIMENTO, HR_ATENDIMENTO, DT_ALTA, HR_ALTA2,
            CD_CONVENIO, NM_CONVENIO, CD_ORI_ATE, DS_ORI_ATE,
            VL_DESCONTO, VL_CUENTA_FAT, VL_HOSPITAL, VL_FACTURA,
            VL_AJENOS, VL_DUPLICATA, VL_RECEBIDO, VL_SALDO,
            DURACION_HORAS, FLAG_SALDO_NEGATIVO, FLAG_DISCREPANCIA, FLAG_OUTLIER_TIEMPO,
            HASH_REGISTRO, ID_CARGA_ULTIMA
        )
        SELECT
            @SISTEMA_ORIGEN, V.CD_ATENDIMENTO, V.CD_PACIENTE, V.NM_PACIENTE,
            V.DT_ATENDIMENTO, V.HR_ATENDIMENTO, V.DT_ALTA, V.HR_ALTA2,
            V.CD_CONVENIO, V.NM_CONVENIO, V.CD_ORI_ATE, V.DS_ORI_ATE,
            V.VL_DESCONTO, V.VL_CUENTA_FAT, V.VL_HOSPITAL, V.VL_FACTURA,
            V.VL_AJENOS, V.VL_DUPLICATA, V.VL_RECEBIDO, V.VL_SALDO,
            CASE WHEN V.HR_ALTA2 IS NULL THEN NULL
                 ELSE CONVERT(DECIMAL(10,2), DATEDIFF(SECOND, V.HR_ATENDIMENTO, V.HR_ALTA2) / 3600.0) END,
            CASE WHEN V.VL_SALDO < 0 THEN 1 ELSE 0 END,
            CASE WHEN ABS(V.VL_CUENTA_FAT - (V.VL_HOSPITAL + V.VL_AJENOS)) > 0.01 THEN 1 ELSE 0 END,
            CASE WHEN V.HR_ALTA2 IS NOT NULL
                      AND (DATEDIFF(SECOND, V.HR_ATENDIMENTO, V.HR_ALTA2) < 0
                           OR DATEDIFF(SECOND, V.HR_ATENDIMENTO, V.HR_ALTA2) > 720 * 3600)
                 THEN 1 ELSE 0 END,
            V.HASH_REGISTRO, @ID_CARGA
        FROM #Validos V
        WHERE NOT EXISTS
        (
            SELECT 1
            FROM stg.STG_ATENCIONES T WITH (UPDLOCK, HOLDLOCK)
            WHERE T.SISTEMA_ORIGEN = @SISTEMA_ORIGEN
              AND T.CD_ATENDIMENTO = V.CD_ATENDIMENTO
        );

        SET @Insertadas = @@ROWCOUNT;

        UPDATE ctl.ETL_CARGAS
           SET ESTADO = 'STG_OK',
               FECHA_FIN = SYSUTCDATETIME(),
               FILAS_RAW = (SELECT COUNT_BIG(*) FROM landing.RAW_ATENCIONES WHERE ID_CARGA = @ID_CARGA),
               FILAS_VALIDAS = @Validas,
               FILAS_INSERTADAS = @Insertadas,
               FILAS_ACTUALIZADAS = @Actualizadas,
               FILAS_RECHAZADAS = @Rechazadas,
               MENSAJE = N'Procesamiento de atenciones finalizado.'
         WHERE ID_CARGA = @ID_CARGA;

        INSERT INTO ctl.ETL_LOG_DETALLE(ID_CARGA, PAQUETE, TAREA, NIVEL, MENSAJE)
        VALUES (@ID_CARGA, N'ETL_ATENCIONES', N'usp_ProcesarAtencionesDesdeRaw', 'INFO',
                CONCAT(N'Válidas: ', @Validas, N'; insertadas: ', @Insertadas,
                       N'; actualizadas: ', @Actualizadas, N'; filas rechazadas: ', @Rechazadas, N'.'));

        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF XACT_STATE() <> 0 ROLLBACK TRANSACTION;

        UPDATE ctl.ETL_CARGAS
           SET ESTADO = 'ERROR',
               FECHA_FIN = SYSUTCDATETIME(),
               MENSAJE = LEFT(ERROR_MESSAGE(), 2000)
         WHERE ID_CARGA = @ID_CARGA;

        INSERT INTO ctl.ETL_LOG_DETALLE(ID_CARGA, PAQUETE, TAREA, NIVEL, MENSAJE, DETALLE)
        VALUES (@ID_CARGA, N'ETL_ATENCIONES', N'usp_ProcesarAtencionesDesdeRaw', 'ERROR',
                N'Error durante el procesamiento de atenciones.', ERROR_MESSAGE());

        THROW;
    END CATCH;
END;
GO

/*==============================================================================
  6. VISTAS DE MONITOREO
==============================================================================*/
CREATE OR ALTER VIEW ctl.vw_ResumenCargas
AS
SELECT
    C.ID_CARGA,
    C.COD_PROCESO,
    C.SISTEMA_ORIGEN,
    C.TIPO_ORIGEN,
    C.NOMBRE_ARCHIVO,
    C.FECHA_INICIO,
    C.FECHA_FIN,
    C.ESTADO,
    C.FILAS_LEIDAS,
    C.FILAS_RAW,
    C.FILAS_VALIDAS,
    C.FILAS_INSERTADAS,
    C.FILAS_ACTUALIZADAS,
    C.FILAS_RECHAZADAS,
    COUNT_BIG(E.ID_ERROR) AS TOTAL_ERRORES,
    C.MENSAJE
FROM ctl.ETL_CARGAS C
LEFT JOIN ctl.ETL_ERRORES E ON E.ID_CARGA = C.ID_CARGA
GROUP BY
    C.ID_CARGA, C.COD_PROCESO, C.SISTEMA_ORIGEN, C.TIPO_ORIGEN,
    C.NOMBRE_ARCHIVO, C.FECHA_INICIO, C.FECHA_FIN, C.ESTADO,
    C.FILAS_LEIDAS, C.FILAS_RAW, C.FILAS_VALIDAS, C.FILAS_INSERTADAS,
    C.FILAS_ACTUALIZADAS, C.FILAS_RECHAZADAS, C.MENSAJE;
GO

CREATE OR ALTER VIEW ctl.vw_AtencionesConErrores
AS
SELECT
    E.ID_ERROR, E.ID_CARGA, E.ENTIDAD, E.NUMERO_FILA, E.CLAVE_NEGOCIO,
    E.COLUMNA, E.VALOR_ORIGEN, E.COD_ERROR, E.MENSAJE_ERROR, E.FECHA_ERROR
FROM ctl.ETL_ERRORES E
WHERE E.ENTIDAD = 'ATENCIONES';
GO

/*==============================================================================
  7. CONSULTAS DE VERIFICACION
==============================================================================*/
-- SELECT * FROM ctl.vw_ResumenCargas ORDER BY ID_CARGA DESC;
-- SELECT * FROM ctl.vw_AtencionesConErrores WHERE ID_CARGA = <ID_CARGA>;
-- SELECT COUNT_BIG(*) AS TOTAL_RAW FROM landing.RAW_ATENCIONES;
-- SELECT COUNT_BIG(*) AS TOTAL_STG FROM stg.STG_ATENCIONES;
-- SELECT TOP (100) * FROM stg.STG_ATENCIONES ORDER BY FECHA_ULTIMA_ACT DESC;
-- SELECT * FROM ctl.ETL_LOG_DETALLE ORDER BY ID_LOG DESC;
GO

/*
===============================================================================
  8. EJEMPLO DE INICIO DE LOTE (ejecutar manualmente para pruebas)
===============================================================================
DECLARE @ID_CARGA BIGINT;

INSERT INTO ctl.ETL_CARGAS (COD_PROCESO, SISTEMA_ORIGEN, TIPO_ORIGEN, NOMBRE_ARCHIVO, RUTA_ARCHIVO)
VALUES ('ETL_ATENCIONES_CSV', 'ORACLE_MV', 'CSV', 'ATENCIONES.csv', NULL);

SET @ID_CARGA = SCOPE_IDENTITY();

SELECT @ID_CARGA AS ID_CARGA_NUEVO;

-- Luego SSIS inserta las filas del CSV en landing.RAW_ATENCIONES
-- usando el ID_CARGA y NUMERO_FILA.
-- Finalmente:
-- EXEC stg.usp_ProcesarAtencionesDesdeRaw @ID_CARGA = @ID_CARGA;
===============================================================================
*/
