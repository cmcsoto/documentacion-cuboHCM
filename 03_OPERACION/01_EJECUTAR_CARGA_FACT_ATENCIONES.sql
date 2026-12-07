/*=============================================================================
  Operación recurrente: cargar/actualizar FACT_ATENCIONES.
  El procedimiento dbo.usp_CargarFactAtenciones ya existe en la instancia
  confirmada (definición de 4,880 caracteres) y fue ejecutado desde SSIS.
  Este archivo NO reemplaza ni altera su definición; solo la invoca.
=============================================================================*/
USE [DW_HOSPITAL];
GO
IF OBJECT_ID(N'dbo.usp_CargarFactAtenciones', N'P') IS NULL
    THROW 52101, 'No existe dbo.usp_CargarFactAtenciones. Restaurar su definición original antes de ejecutar.', 1;
EXEC dbo.usp_CargarFactAtenciones;
GO
