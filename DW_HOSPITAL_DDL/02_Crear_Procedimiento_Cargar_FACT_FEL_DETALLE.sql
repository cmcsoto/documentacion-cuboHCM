/*
    Define dbo.usp_Cargar_FACT_FEL_DETALLE en DW_HOSPITAL.
    Carga y sincroniza el histórico de FEL según las reglas de la consulta acordada.
    Este archivo crea/actualiza el procedimiento; no lo ejecuta.

    La ejecución requiere SELECT sobre FEL.dbo.Dte y FEL.dbo.DteDetalle,
    ALLOW_SNAPSHOT_ISOLATION ON en FEL y DW_HOSPITAL, y que DIM_FECHA
    cubra todas las fechas de los detalles seleccionados. Consulte al DBA
    antes de activar la instantánea: puede aumentar el uso de versionado.

    El procedimiento registra su propia carga en
    DW_HOSPITAL_STAGING.ctl.ETL_CARGAS. La fact y FACT_OK se confirman juntos;
    si falla la carga, se revierte la fact y se registra ERROR.
*/
USE [DW_HOSPITAL];
GO

CREATE OR ALTER PROCEDURE [dbo].[usp_Cargar_FACT_FEL_DETALLE]
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    IF @@TRANCOUNT <> 0
        THROW 51117, N'Ejecute la carga sin una transacción externa.', 1;

    IF (@@OPTIONS & 2) = 2
        THROW 51121, N'Deshabilite IMPLICIT_TRANSACTIONS antes de ejecutar la carga.', 1;

    DECLARE @ID_CARGA bigint;
    DECLARE @FECHA_CARGA datetime;
    DECLARE @FILAS_FUENTE bigint;
    DECLARE @FILAS_SIN_DIM_FECHA bigint;
    DECLARE @MIN_FECHA_SIN_DIM date;
    DECLARE @INSERTADAS bigint = 0;
    DECLARE @ACTUALIZADAS bigint = 0;
    DECLARE @ELIMINADAS bigint = 0;
    DECLARE @LOCK_RESULT int;
    DECLARE @MENSAJE nvarchar(2048);
    DECLARE @ERROR_ORIGINAL nvarchar(2048);

    BEGIN TRY
        SET TRANSACTION ISOLATION LEVEL READ COMMITTED;

        INSERT INTO [DW_HOSPITAL_STAGING].[ctl].[ETL_CARGAS]
            ([COD_PROCESO], [SISTEMA_ORIGEN], [TIPO_ORIGEN])
        VALUES ('ETL_FACT_FEL', 'FEL', 'SQLSERVER');

        SET @ID_CARGA = CONVERT(bigint, SCOPE_IDENTITY());

        IF @ID_CARGA IS NULL
            THROW 51110, N'No se pudo obtener el identificador de la carga FEL.', 1;

        IF OBJECT_ID(N'dbo.FACT_FEL_DETALLE', N'U') IS NULL
            THROW 51111, N'No existe dbo.FACT_FEL_DETALLE. Ejecute primero dbo.usp_Crear_FACT_FEL_DETALLE.', 1;

        IF DB_ID(N'FEL') IS NULL
            THROW 51112, N'No está disponible la base de origen FEL en esta instancia.', 1;

        IF OBJECT_ID(N'FEL.dbo.Dte', N'U') IS NULL OR OBJECT_ID(N'FEL.dbo.DteDetalle', N'U') IS NULL
            THROW 51113, N'No se encontraron FEL.dbo.Dte y FEL.dbo.DteDetalle o no son visibles para el usuario.', 1;

        IF NOT EXISTS
           (SELECT 1 FROM sys.databases WHERE name = N'FEL' AND snapshot_isolation_state = 1)
           OR NOT EXISTS
           (SELECT 1 FROM sys.databases WHERE name = DB_NAME() AND snapshot_isolation_state = 1)
            THROW 51118, N'SNAPSHOT no está habilitado en FEL y DW_HOSPITAL. Consulte al DBA; no se modificó la fact.', 1;

        CREATE TABLE #FUENTE
        (
        [ID_DETALLE]                bigint          NOT NULL,
        [SK_FECHA_DTE]              int             NULL,
        [ID_DTE]                    bigint          NOT NULL,
        [LINEA]                     int             NOT NULL,
        [SERIE_DTE]                 varchar(50) COLLATE DATABASE_DEFAULT NULL,
        [NUMERO_DTE]                bigint          NULL,
        [DOCUMENTO]                 varchar(70) COLLATE DATABASE_DEFAULT NULL,
        [UUID]                      varchar(50) COLLATE DATABASE_DEFAULT NULL,
        [FECHA_DTE]                 datetime        NOT NULL,
        [ID_TIPO_DOCUMENTO]         bigint          NOT NULL,
        [ID_MONEDA]                 bigint          NOT NULL,
        [TIPO_CAMBIO]               decimal(18, 2)  NULL,
        [TIPO_FACTURA]              varchar(10) COLLATE DATABASE_DEFAULT NOT NULL,
        [ORIGEN_ATENCION]           varchar(100) COLLATE DATABASE_DEFAULT NOT NULL,
        [NM_CONVENIO]               varchar(200) COLLATE DATABASE_DEFAULT NOT NULL,
        [ESTABLECIMIENTO_SAT]       varchar(100) COLLATE DATABASE_DEFAULT NOT NULL,
        [CLIENTE]                   varchar(200) COLLATE DATABASE_DEFAULT NULL,
        [NIT_CLIENTE]               varchar(50) COLLATE DATABASE_DEFAULT NULL,
        [DS_GRU_FAT]                varchar(max) COLLATE DATABASE_DEFAULT NOT NULL,
        [SUBTOTAL]                  decimal(18, 2)  NOT NULL,
        [MONTO_SIN_IMPUESTO]        decimal(18, 2)  NOT NULL,
        [SUBTOTAL_ORIGEN]           decimal(18, 2)  NOT NULL,
        [MONTO_SIN_IMPUESTO_ORIGEN] decimal(18, 2)  NOT NULL,

        PRIMARY KEY CLUSTERED ([ID_DETALLE])
        );

        SET TRANSACTION ISOLATION LEVEL SNAPSHOT;
        BEGIN TRANSACTION;

        EXEC @LOCK_RESULT = sys.sp_getapplock
            @Resource = N'dbo.usp_Cargar_FACT_FEL_DETALLE',
            @LockMode = N'Exclusive',
            @LockOwner = N'Transaction',
            @LockTimeout = 0;

        IF @LOCK_RESULT < 0
            THROW 51116, N'No se pudo obtener el bloqueo exclusivo de carga FEL.', 1;

        SET @FECHA_CARGA = GETDATE();

    INSERT INTO #FUENTE
    (
        [ID_DETALLE],
        [SK_FECHA_DTE],
        [ID_DTE],
        [LINEA],
        [SERIE_DTE],
        [NUMERO_DTE],
        [DOCUMENTO],
        [UUID],
        [FECHA_DTE],
        [ID_TIPO_DOCUMENTO],
        [ID_MONEDA],
        [TIPO_CAMBIO],
        [TIPO_FACTURA],
        [ORIGEN_ATENCION],
        [NM_CONVENIO],
        [ESTABLECIMIENTO_SAT],
        [CLIENTE],
        [NIT_CLIENTE],
        [DS_GRU_FAT],
        [SUBTOTAL],
        [MONTO_SIN_IMPUESTO],
        [SUBTOTAL_ORIGEN],
        [MONTO_SIN_IMPUESTO_ORIGEN]
    )
    SELECT
        B.[IdDetalle],
        DF.[SK_FECHA],
        A.[IdDte],
        B.[Linea],
        A.[SerieDte] COLLATE DATABASE_DEFAULT,
        A.[NumeroDte],
        (A.[SerieDte] + '-' + CONVERT(varchar(30), A.[NumeroDte])) COLLATE DATABASE_DEFAULT,
        A.[UUID] COLLATE DATABASE_DEFAULT,
        A.[FechaDte],
        A.[IdTipoDocumento],
        A.[IdMoneda],
        A.[TipoDeCambio],
        'CHM',
        '',
        '',
        'FACTURA PAGADA - PARQUEO',
        A.[Cliente] COLLATE DATABASE_DEFAULT,
        A.[NitCliente] COLLATE DATABASE_DEFAULT,
        CONVERT(varchar(max), B.[Descripcion]) COLLATE DATABASE_DEFAULT,
        B.[SubTotal],
        B.[MontoSinImpuesto],
        B.[SubTotal],
        B.[MontoSinImpuesto]
    FROM [FEL].[dbo].[Dte] AS A
    INNER JOIN [FEL].[dbo].[DteDetalle] AS B
        ON B.[IdDte] = A.[IdDte]
    LEFT JOIN [dbo].[DIM_FECHA] AS DF
        ON DF.[FECHA] = CONVERT(date, A.[FechaDte])
    WHERE A.[FechaAnulacion] IS NULL
      AND A.[IdTipoDocumento] NOT IN (5)
      AND A.[SerieDocumento] COLLATE SQL_Latin1_General_CP1_CI_AS
            = 'HN1' COLLATE SQL_Latin1_General_CP1_CI_AS
      AND A.[SerieDte] COLLATE SQL_Latin1_General_CP1_CI_AS
            NOT LIKE '%**PRUEBAS**%' COLLATE SQL_Latin1_General_CP1_CI_AS

    UNION ALL

    SELECT
        B.[IdDetalle],
        DF.[SK_FECHA],
        A.[IdDte],
        B.[Linea],
        A.[SerieDte] COLLATE DATABASE_DEFAULT,
        A.[NumeroDte],
        (A.[SerieDte] + '-' + CONVERT(varchar(30), A.[NumeroDte])) COLLATE DATABASE_DEFAULT,
        A.[UUID] COLLATE DATABASE_DEFAULT,
        A.[FechaDte],
        A.[IdTipoDocumento],
        A.[IdMoneda],
        A.[TipoDeCambio],
        'HCM',
        'HOSPITALIZACION CENTRAL',
        CASE
            WHEN A.[NitCliente] COLLATE SQL_Latin1_General_CP1_CI_AS = '28794435' THEN N'MEDIPROCESOS, S.A.'
            WHEN A.[NitCliente] COLLATE SQL_Latin1_General_CP1_CI_AS = '331554' THEN N'BMI COMPAÑIA DE SEGUROS DE GUATEMALA, S.A.'
            WHEN A.[NitCliente] COLLATE SQL_Latin1_General_CP1_CI_AS = '324396' THEN N'SEGUROS UNIVERSALES, SOCIEDAD ANONIMA.'
            WHEN A.[NitCliente] COLLATE SQL_Latin1_General_CP1_CI_AS = '725269' THEN N'PAN-AMERICAN LIFE DE GUATEMALA'
            WHEN A.[NitCliente] COLLATE SQL_Latin1_General_CP1_CI_AS = '337854' THEN N'HOSPITAL CENTRO MEDICO'
            WHEN A.[NitCliente] COLLATE SQL_Latin1_General_CP1_CI_AS = '321737' THEN N'SEGUROS G & T, S.A.'
            WHEN A.[NitCliente] COLLATE SQL_Latin1_General_CP1_CI_AS = '650573163' THEN N'BUPA USA MEDICAL'
            WHEN A.[NitCliente] COLLATE SQL_Latin1_General_CP1_CI_AS = '78562246' THEN N'SEGURO IRIS GLOBAL'
            WHEN A.[NitCliente] COLLATE SQL_Latin1_General_CP1_CI_AS = '30126631' THEN N'MAWDY'
            WHEN A.[NitCliente] COLLATE SQL_Latin1_General_CP1_CI_AS = '83868542' THEN N'BUPA GUATEMALA COMPAÑIA DE SEGUROS, S.A.'
            WHEN A.[NitCliente] COLLATE SQL_Latin1_General_CP1_CI_AS = '744557' THEN N'ASEGURADORA GENERAL S.A.'
            WHEN A.[NitCliente] COLLATE SQL_Latin1_General_CP1_CI_AS = '64043665' THEN N'COMUNICACIONES FUTBOL CLUB S. A.'
            WHEN A.[NitCliente] COLLATE SQL_Latin1_General_CP1_CI_AS = '4521587' THEN N'INDUSTRIA DE HAMBURGUESAS (MCDONAL´S)'
            WHEN A.[NitCliente] COLLATE SQL_Latin1_General_CP1_CI_AS = '455269242' THEN N'VIP UNIVERSAL MEDICAL INSURANCE GROUP / VUMI GROUP'
            WHEN A.[NitCliente] COLLATE SQL_Latin1_General_CP1_CI_AS = '8466114' THEN N'MAPFRE SEGUROS GUATEMALA'
            WHEN A.[NitCliente] COLLATE SQL_Latin1_General_CP1_CI_AS = '12455350' THEN N'SEGUROS AGROMERCANTIL (BAM)'
            WHEN A.[NitCliente] COLLATE SQL_Latin1_General_CP1_CI_AS = '650155997' THEN N'SEGUROS BMI'
            WHEN A.[NitCliente] COLLATE SQL_Latin1_General_CP1_CI_AS = '34627790' THEN N'EMPRESA PROMOTORA SERVICIOS DE SALUD S.A.'
            WHEN A.[NitCliente] COLLATE SQL_Latin1_General_CP1_CI_AS = '83413855' THEN N'ABBVIE'
            ELSE N'PARTICULAR'
        END,
        'FACTURA CAMBIARIA',
        A.[Cliente] COLLATE DATABASE_DEFAULT,
        A.[NitCliente] COLLATE DATABASE_DEFAULT,
        CONVERT(varchar(max), B.[Descripcion]) COLLATE DATABASE_DEFAULT,
        CASE WHEN A.[IdTipoDocumento] = 3 THEN B.[SubTotal] * -1 ELSE B.[SubTotal] END,
        CASE WHEN A.[IdTipoDocumento] = 3 THEN B.[MontoSinImpuesto] * -1 ELSE B.[MontoSinImpuesto] END,
        B.[SubTotal],
        B.[MontoSinImpuesto]
    FROM [FEL].[dbo].[Dte] AS A
    INNER JOIN [FEL].[dbo].[DteDetalle] AS B
        ON B.[IdDte] = A.[IdDte]
    LEFT JOIN [dbo].[DIM_FECHA] AS DF
        ON DF.[FECHA] = CONVERT(date, A.[FechaDte])
    WHERE A.[FechaAnulacion] IS NULL
      AND A.[IdTipoDocumento] NOT IN (5)
      AND A.[SerieDocumento] COLLATE SQL_Latin1_General_CP1_CI_AS
            <> 'HN1' COLLATE SQL_Latin1_General_CP1_CI_AS
      AND A.[SerieDte] COLLATE SQL_Latin1_General_CP1_CI_AS
            NOT LIKE '%PRUEBA%' COLLATE SQL_Latin1_General_CP1_CI_AS;

    SELECT @FILAS_FUENTE = COUNT_BIG(*) FROM #FUENTE;

    IF @FILAS_FUENTE = 0
        THROW 51114, N'La consulta histórica de FEL no devolvió detalles; se cancela para proteger la fact existente.', 1;

    SELECT
        @FILAS_SIN_DIM_FECHA = COUNT_BIG(*),
        @MIN_FECHA_SIN_DIM = MIN(CONVERT(date, [FECHA_DTE]))
    FROM #FUENTE
    WHERE [SK_FECHA_DTE] IS NULL;

    IF @FILAS_SIN_DIM_FECHA > 0
    BEGIN
        SET @MENSAJE = CONCAT(
            N'DIM_FECHA no cubre ', @FILAS_SIN_DIM_FECHA,
            N' detalles FEL. La primera fecha sin dimensión es ',
            CONVERT(nvarchar(10), @MIN_FECHA_SIN_DIM, 23),
            N'. Amplíe DIM_FECHA y vuelva a ejecutar.'
        );
        THROW 51115, @MENSAJE, 1;
    END;

        UPDATE T
        SET
            T.[SK_FECHA_DTE] = S.[SK_FECHA_DTE],
            T.[ID_DTE] = S.[ID_DTE],
            T.[LINEA] = S.[LINEA],
            T.[SERIE_DTE] = S.[SERIE_DTE],
            T.[NUMERO_DTE] = S.[NUMERO_DTE],
            T.[DOCUMENTO] = S.[DOCUMENTO],
            T.[UUID] = S.[UUID],
            T.[FECHA_DTE] = S.[FECHA_DTE],
            T.[ID_TIPO_DOCUMENTO] = S.[ID_TIPO_DOCUMENTO],
            T.[ID_MONEDA] = S.[ID_MONEDA],
            T.[TIPO_CAMBIO] = S.[TIPO_CAMBIO],
            T.[TIPO_FACTURA] = S.[TIPO_FACTURA],
            T.[ORIGEN_ATENCION] = S.[ORIGEN_ATENCION],
            T.[NM_CONVENIO] = S.[NM_CONVENIO],
            T.[ESTABLECIMIENTO_SAT] = S.[ESTABLECIMIENTO_SAT],
            T.[CLIENTE] = S.[CLIENTE],
            T.[NIT_CLIENTE] = S.[NIT_CLIENTE],
            T.[DS_GRU_FAT] = S.[DS_GRU_FAT],
            T.[SUBTOTAL] = S.[SUBTOTAL],
            T.[MONTO_SIN_IMPUESTO] = S.[MONTO_SIN_IMPUESTO],
            T.[SUBTOTAL_ORIGEN] = S.[SUBTOTAL_ORIGEN],
            T.[MONTO_SIN_IMPUESTO_ORIGEN] = S.[MONTO_SIN_IMPUESTO_ORIGEN],
            T.[ID_CARGA] = @ID_CARGA,
            T.[FECHA_CARGA] = @FECHA_CARGA
        FROM [dbo].[FACT_FEL_DETALLE] AS T
        INNER JOIN #FUENTE AS S
            ON S.[ID_DETALLE] = T.[ID_DETALLE]
        WHERE EXISTS
        (
            SELECT
                T.[SK_FECHA_DTE], T.[ID_DTE], T.[LINEA],
                CONVERT(varbinary(max), T.[SERIE_DTE]),
                T.[NUMERO_DTE], CONVERT(varbinary(max), T.[DOCUMENTO]),
                CONVERT(varbinary(max), T.[UUID]), T.[FECHA_DTE],
                T.[ID_TIPO_DOCUMENTO], T.[ID_MONEDA], T.[TIPO_CAMBIO],
                CONVERT(varbinary(max), T.[TIPO_FACTURA]),
                CONVERT(varbinary(max), T.[ORIGEN_ATENCION]),
                CONVERT(varbinary(max), T.[NM_CONVENIO]),
                CONVERT(varbinary(max), T.[ESTABLECIMIENTO_SAT]),
                CONVERT(varbinary(max), T.[CLIENTE]),
                CONVERT(varbinary(max), T.[NIT_CLIENTE]),
                CONVERT(varbinary(max), T.[DS_GRU_FAT]),
                T.[SUBTOTAL], T.[MONTO_SIN_IMPUESTO],
                T.[SUBTOTAL_ORIGEN], T.[MONTO_SIN_IMPUESTO_ORIGEN]
            EXCEPT
            SELECT
                S.[SK_FECHA_DTE], S.[ID_DTE], S.[LINEA],
                CONVERT(varbinary(max), S.[SERIE_DTE]),
                S.[NUMERO_DTE], CONVERT(varbinary(max), S.[DOCUMENTO]),
                CONVERT(varbinary(max), S.[UUID]), S.[FECHA_DTE],
                S.[ID_TIPO_DOCUMENTO], S.[ID_MONEDA], S.[TIPO_CAMBIO],
                CONVERT(varbinary(max), S.[TIPO_FACTURA]),
                CONVERT(varbinary(max), S.[ORIGEN_ATENCION]),
                CONVERT(varbinary(max), S.[NM_CONVENIO]),
                CONVERT(varbinary(max), S.[ESTABLECIMIENTO_SAT]),
                CONVERT(varbinary(max), S.[CLIENTE]),
                CONVERT(varbinary(max), S.[NIT_CLIENTE]),
                CONVERT(varbinary(max), S.[DS_GRU_FAT]),
                S.[SUBTOTAL], S.[MONTO_SIN_IMPUESTO],
                S.[SUBTOTAL_ORIGEN], S.[MONTO_SIN_IMPUESTO_ORIGEN]
        );

        SET @ACTUALIZADAS = @@ROWCOUNT;

        INSERT INTO [dbo].[FACT_FEL_DETALLE]
        (
            [ID_DETALLE],
            [SK_FECHA_DTE],
            [ID_DTE],
            [LINEA],
            [SERIE_DTE],
            [NUMERO_DTE],
            [DOCUMENTO],
            [UUID],
            [FECHA_DTE],
            [ID_TIPO_DOCUMENTO],
            [ID_MONEDA],
            [TIPO_CAMBIO],
            [TIPO_FACTURA],
            [ORIGEN_ATENCION],
            [NM_CONVENIO],
            [ESTABLECIMIENTO_SAT],
            [CLIENTE],
            [NIT_CLIENTE],
            [DS_GRU_FAT],
            [SUBTOTAL],
            [MONTO_SIN_IMPUESTO],
            [SUBTOTAL_ORIGEN],
            [MONTO_SIN_IMPUESTO_ORIGEN],
            [ID_CARGA],
            [FECHA_CARGA]
        )
        SELECT
            S.[ID_DETALLE],
            S.[SK_FECHA_DTE],
            S.[ID_DTE],
            S.[LINEA],
            S.[SERIE_DTE],
            S.[NUMERO_DTE],
            S.[DOCUMENTO],
            S.[UUID],
            S.[FECHA_DTE],
            S.[ID_TIPO_DOCUMENTO],
            S.[ID_MONEDA],
            S.[TIPO_CAMBIO],
            S.[TIPO_FACTURA],
            S.[ORIGEN_ATENCION],
            S.[NM_CONVENIO],
            S.[ESTABLECIMIENTO_SAT],
            S.[CLIENTE],
            S.[NIT_CLIENTE],
            S.[DS_GRU_FAT],
            S.[SUBTOTAL],
            S.[MONTO_SIN_IMPUESTO],
            S.[SUBTOTAL_ORIGEN],
            S.[MONTO_SIN_IMPUESTO_ORIGEN],
            @ID_CARGA,
            @FECHA_CARGA
        FROM #FUENTE AS S
        WHERE NOT EXISTS
        (
            SELECT 1
            FROM [dbo].[FACT_FEL_DETALLE] AS T WITH (UPDLOCK, HOLDLOCK)
            WHERE T.[ID_DETALLE] = S.[ID_DETALLE]
        );

        SET @INSERTADAS = @@ROWCOUNT;

        DELETE T
        FROM [dbo].[FACT_FEL_DETALLE] AS T
        WHERE NOT EXISTS
        (
            SELECT 1
            FROM #FUENTE AS S
            WHERE S.[ID_DETALLE] = T.[ID_DETALLE]
        );

        SET @ELIMINADAS = @@ROWCOUNT;

        SET TRANSACTION ISOLATION LEVEL READ COMMITTED;

        UPDATE [DW_HOSPITAL_STAGING].[ctl].[ETL_CARGAS]
        SET [ESTADO] = 'FACT_OK',
            [FECHA_FIN] = SYSUTCDATETIME(),
            [FILAS_LEIDAS] = @FILAS_FUENTE,
            [FILAS_VALIDAS] = @FILAS_FUENTE,
            [FILAS_INSERTADAS] = @INSERTADAS,
            [FILAS_ACTUALIZADAS] = @ACTUALIZADAS,
            [MENSAJE] = CONCAT(N'Detalles eliminados en sincronización: ', @ELIMINADAS)
        WHERE [ID_CARGA] = @ID_CARGA
          AND [COD_PROCESO] = 'ETL_FACT_FEL'
          AND [ESTADO] = 'INICIADA';

        IF @@ROWCOUNT <> 1
            THROW 51122, N'No se pudo finalizar el control de la carga FEL.', 1;

        COMMIT TRANSACTION;

        SELECT
            @ID_CARGA AS ID_CARGA,
            @FECHA_CARGA AS FECHA_CARGA,
            @FILAS_FUENTE AS FILAS_FUENTE,
            @INSERTADAS AS FILAS_INSERTADAS,
            @ACTUALIZADAS AS FILAS_ACTUALIZADAS,
            @ELIMINADAS AS FILAS_ELIMINADAS;
    END TRY
    BEGIN CATCH
        SET @ERROR_ORIGINAL = ERROR_MESSAGE();

        IF XACT_STATE() <> 0
            ROLLBACK TRANSACTION;

        IF @ID_CARGA IS NOT NULL
        BEGIN
            BEGIN TRY
                SET TRANSACTION ISOLATION LEVEL READ COMMITTED;

                UPDATE [DW_HOSPITAL_STAGING].[ctl].[ETL_CARGAS]
                SET [ESTADO] = 'ERROR',
                    [FECHA_FIN] = SYSUTCDATETIME(),
                    [MENSAJE] = @ERROR_ORIGINAL
                WHERE [ID_CARGA] = @ID_CARGA
                  AND [COD_PROCESO] = 'ETL_FACT_FEL'
                  AND [ESTADO] = 'INICIADA';

                IF @@ROWCOUNT <> 1
                    THROW 51123, N'No se pudo actualizar el estado de error de la carga FEL.', 1;
            END TRY
            BEGIN CATCH
                SET @MENSAJE = CONCAT(
                    N'Error de carga: ', LEFT(@ERROR_ORIGINAL, 900),
                    N'. No se pudo registrar ERROR: ', LEFT(ERROR_MESSAGE(), 900)
                );
                THROW 51124, @MENSAJE, 1;
            END CATCH;
        END;

        THROW;
    END CATCH;
END;
GO
