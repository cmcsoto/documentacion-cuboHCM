
USE DW_HOSPITAL;
GO

BEGIN TRY
    BEGIN TRANSACTION;

    UPDATE dbo.DIM_CONVENIO
    SET
        TIPO_CONVENIO =
            CASE
                WHEN CD_CONVENIO = 3 THEN 'PARTICULAR'
                ELSE 'SEGURO_MEDICO'
            END,

        ES_PARTICULAR =
            CASE
                WHEN CD_CONVENIO = 3 THEN 1
                ELSE 0
            END,

        ES_SEGURO =
            CASE
                WHEN CD_CONVENIO <> 3 THEN 1
                ELSE 0
            END,

        PAIS_ORIGEN =
            CASE
                WHEN UPPER(NM_CONVENIO) LIKE '%BUPA%'
                  OR UPPER(NM_CONVENIO) LIKE '%PAN-AMERICAN%'
                    THEN 'Internacional'
                ELSE 'Guatemala'
            END,

        ACTIVO = 1;

    COMMIT TRANSACTION;

    PRINT 'DIM_CONVENIO actualizada correctamente';

END TRY
BEGIN CATCH

    IF @@TRANCOUNT > 0
        ROLLBACK TRANSACTION;

    THROW;

END CATCH;
GO
