CREATE   PROCEDURE dbo.usp_CargarFactAtenciones
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @FILAS_ACTUALIZADAS INT = 0;
    DECLARE @FILAS_INSERTADAS INT = 0;

    BEGIN TRY
        BEGIN TRANSACTION;

        -- 1. Actualizar atenciones existentes
        UPDATE F
        SET
            F.SK_PACIENTE = P.SK_PACIENTE,
            F.SK_FECHA_ATE = FE.SK_FECHA,
            F.SK_FECHA_ALTA = FA.SK_FECHA,
            F.SK_CONVENIO = C.SK_CONVENIO,
            F.SK_SERVICIO = V.SK_SERVICIO,
            F.SK_HORA_ATE = H.SK_HORA,

            F.HR_ATENDIMENTO = S.HR_ATENDIMENTO,
            F.HR_ALTA2 = S.HR_ALTA2,
            F.DURACION_HORAS = S.DURACION_HORAS,

            F.VL_CUENTA_FAT = S.VL_CUENTA_FAT,
            F.VL_HOSPITAL = S.VL_HOSPITAL,
            F.VL_AJENOS = S.VL_AJENOS,
            F.VL_DESCONTO = S.VL_DESCONTO,
            F.VL_FACTURA = S.VL_FACTURA,
            F.VL_DUPLICATA = S.VL_DUPLICATA,
            F.VL_RECEBIDO = S.VL_RECEBIDO,
            F.VL_SALDO = S.VL_SALDO,

            F.FLAG_SALDO_NEGATIVO = S.FLAG_SALDO_NEGATIVO,
            F.FLAG_DISCREPANCIA = S.FLAG_DISCREPANCIA,
            F.FLAG_OUTLIER_TIEMPO = S.FLAG_OUTLIER_TIEMPO,

            F.ID_CARGA_ULTIMA = S.ID_CARGA_ULTIMA

        FROM dbo.FACT_ATENCIONES F

        INNER JOIN DW_HOSPITAL_STAGING.stg.STG_ATENCIONES S
            ON S.SISTEMA_ORIGEN = F.SISTEMA_ORIGEN
           AND S.CD_ATENDIMENTO = F.CD_ATENDIMENTO

        INNER JOIN dbo.DIM_PACIENTE P
            ON P.CD_PACIENTE = S.CD_PACIENTE

        INNER JOIN dbo.DIM_FECHA FE
            ON FE.FECHA = S.DT_ATENDIMENTO

        LEFT JOIN dbo.DIM_FECHA FA
            ON FA.FECHA = S.DT_ALTA

        INNER JOIN dbo.DIM_CONVENIO C
            ON C.CD_CONVENIO = S.CD_CONVENIO

        INNER JOIN dbo.DIM_SERVICIO V
            ON V.CD_ORI_ATE = S.CD_ORI_ATE

        INNER JOIN dbo.DIM_HORA H
            ON H.HORA_NUM = DATEPART(HOUR, S.HR_ATENDIMENTO)

        WHERE S.SISTEMA_ORIGEN = 'ORACLE_MV';

        SET @FILAS_ACTUALIZADAS = @@ROWCOUNT;


        -- 2. Insertar atenciones nuevas
        INSERT INTO dbo.FACT_ATENCIONES
        (
            SISTEMA_ORIGEN,
            CD_ATENDIMENTO,
            SK_PACIENTE,
            SK_FECHA_ATE,
            SK_FECHA_ALTA,
            SK_CONVENIO,
            SK_SERVICIO,
            SK_HORA_ATE,
            HR_ATENDIMENTO,
            HR_ALTA2,
            DURACION_HORAS,
            VL_CUENTA_FAT,
            VL_HOSPITAL,
            VL_AJENOS,
            VL_DESCONTO,
            VL_FACTURA,
            VL_DUPLICATA,
            VL_RECEBIDO,
            VL_SALDO,
            FLAG_SALDO_NEGATIVO,
            FLAG_DISCREPANCIA,
            FLAG_OUTLIER_TIEMPO,
            ID_CARGA_ULTIMA
        )
        SELECT
            S.SISTEMA_ORIGEN,
            S.CD_ATENDIMENTO,
            P.SK_PACIENTE,
            FE.SK_FECHA,
            FA.SK_FECHA,
            C.SK_CONVENIO,
            V.SK_SERVICIO,
            H.SK_HORA,
            S.HR_ATENDIMENTO,
            S.HR_ALTA2,
            S.DURACION_HORAS,
            S.VL_CUENTA_FAT,
            S.VL_HOSPITAL,
            S.VL_AJENOS,
            S.VL_DESCONTO,
            S.VL_FACTURA,
            S.VL_DUPLICATA,
            S.VL_RECEBIDO,
            S.VL_SALDO,
            S.FLAG_SALDO_NEGATIVO,
            S.FLAG_DISCREPANCIA,
            S.FLAG_OUTLIER_TIEMPO,
            S.ID_CARGA_ULTIMA

        FROM DW_HOSPITAL_STAGING.stg.STG_ATENCIONES S

        INNER JOIN dbo.DIM_PACIENTE P
            ON P.CD_PACIENTE = S.CD_PACIENTE

        INNER JOIN dbo.DIM_FECHA FE
            ON FE.FECHA = S.DT_ATENDIMENTO

        LEFT JOIN dbo.DIM_FECHA FA
            ON FA.FECHA = S.DT_ALTA

        INNER JOIN dbo.DIM_CONVENIO C
            ON C.CD_CONVENIO = S.CD_CONVENIO

        INNER JOIN dbo.DIM_SERVICIO V
            ON V.CD_ORI_ATE = S.CD_ORI_ATE

        INNER JOIN dbo.DIM_HORA H
            ON H.HORA_NUM = DATEPART(HOUR, S.HR_ATENDIMENTO)

        WHERE S.SISTEMA_ORIGEN = 'ORACLE_MV'
          AND NOT EXISTS
          (
              SELECT 1
              FROM dbo.FACT_ATENCIONES F
              WHERE F.SISTEMA_ORIGEN = S.SISTEMA_ORIGEN
                AND F.CD_ATENDIMENTO = S.CD_ATENDIMENTO
          );

        SET @FILAS_INSERTADAS = @@ROWCOUNT;

        COMMIT TRANSACTION;

        -- 3. Resultado para control de SSIS
        SELECT
            'OK' AS ESTADO,
            @FILAS_INSERTADAS AS FILAS_INSERTADAS,
            @FILAS_ACTUALIZADAS AS FILAS_ACTUALIZADAS,
            @FILAS_INSERTADAS + @FILAS_ACTUALIZADAS AS FILAS_PROCESADAS;

    END TRY
    BEGIN CATCH

        IF @@TRANCOUNT > 0
            ROLLBACK TRANSACTION;

        THROW;

    END CATCH;
END;