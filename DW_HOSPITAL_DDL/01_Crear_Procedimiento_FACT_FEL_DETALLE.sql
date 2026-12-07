/*
    Define dbo.usp_Crear_FACT_FEL_DETALLE en DW_HOSPITAL.
    Al ejecutar el procedimiento crea únicamente la tabla fact y su FK a DIM_FECHA.
    Este archivo crea/actualiza el procedimiento; no lo ejecuta.
*/
USE [DW_HOSPITAL];
GO

CREATE OR ALTER PROCEDURE [dbo].[usp_Crear_FACT_FEL_DETALLE]
AS
BEGIN
    SET NOCOUNT ON;

    IF OBJECT_ID(N'dbo.DIM_FECHA', N'U') IS NULL
        THROW 51100, N'No existe dbo.DIM_FECHA en DW_HOSPITAL.', 1;

    IF OBJECT_ID(N'dbo.FACT_FEL_DETALLE', N'U') IS NOT NULL
    BEGIN
        SELECT N'dbo.FACT_FEL_DETALLE ya existe; no se modificó.' AS Resultado;
        RETURN;
    END;

    CREATE TABLE [dbo].[FACT_FEL_DETALLE]
    (
        [ID_DETALLE]                bigint          NOT NULL,
        [SK_FECHA_DTE]              int             NOT NULL,
        [ID_DTE]                    bigint          NOT NULL,
        [LINEA]                     int             NOT NULL,
        [SERIE_DTE]                 varchar(50)     NULL,
        [NUMERO_DTE]                bigint          NULL,
        [DOCUMENTO]                 varchar(70)     NULL,
        [UUID]                      varchar(50)     NULL,
        [FECHA_DTE]                 datetime        NOT NULL,
        [ID_TIPO_DOCUMENTO]         bigint          NOT NULL,
        [ID_MONEDA]                 bigint          NOT NULL,
        [TIPO_CAMBIO]               decimal(18, 2)  NULL,
        [TIPO_FACTURA]              varchar(10)     NOT NULL,
        [ORIGEN_ATENCION]           varchar(100)    NOT NULL,
        [NM_CONVENIO]               varchar(200)    NOT NULL,
        [ESTABLECIMIENTO_SAT]       varchar(100)    NOT NULL,
        [CLIENTE]                   varchar(200)    NULL,
        [NIT_CLIENTE]               varchar(50)     NULL,
        [DS_GRU_FAT]                varchar(max)    NOT NULL,
        [SUBTOTAL]                  decimal(18, 2)  NOT NULL,
        [MONTO_SIN_IMPUESTO]        decimal(18, 2)  NOT NULL,
        [SUBTOTAL_ORIGEN]           decimal(18, 2)  NOT NULL,
        [MONTO_SIN_IMPUESTO_ORIGEN] decimal(18, 2)  NOT NULL,
        [ID_CARGA]                  bigint          NOT NULL,
        [FECHA_CARGA]               datetime        NOT NULL,

        CONSTRAINT [PK_FACT_FEL_DETALLE]
            PRIMARY KEY CLUSTERED ([ID_DETALLE]),
        CONSTRAINT [FK_FACT_FEL_DETALLE_DIM_FECHA]
            FOREIGN KEY ([SK_FECHA_DTE])
            REFERENCES [dbo].[DIM_FECHA] ([SK_FECHA])
    );

    SELECT N'dbo.FACT_FEL_DETALLE fue creada.' AS Resultado;
END;
GO
