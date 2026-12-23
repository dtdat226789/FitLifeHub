using FitLifeHub.Web.Data;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.Mvc.Filters;
using Microsoft.AspNetCore.Mvc.ModelBinding;
using Microsoft.AspNetCore.Mvc.ViewFeatures;

namespace FitLifeHub.Web.Infrastructure;

/// <summary>
/// Bắt lỗi CSDL chưa được controller xử lý:
/// - Lỗi kết nối: trang "Không kết nối được CSDL" (HTTP 503) kèm hướng dẫn.
/// - Lỗi nghiệp vụ: trang thông báo lỗi (HTTP 400) với nội dung từ stored procedure.
/// Request AJAX nhận JSON { error }.
/// </summary>
public sealed class DatabaseExceptionFilter(IModelMetadataProvider metadata) : IExceptionFilter
{
    public void OnException(ExceptionContext context)
    {
        var (status, view, message, target) = context.Exception switch
        {
            DatabaseUnavailableException e => (503, "DbUnavailable", e.Message, (DbTarget?)e.Target),
            BusinessRuleException e => (400, "BusinessError", e.Message, null),
            _ => (0, "", "", null)
        };
        if (status == 0) return;

        var isAjax = context.HttpContext.Request.Headers.XRequestedWith == "XMLHttpRequest"
                     || context.HttpContext.Request.Headers.Accept.ToString().Contains("application/json");
        if (isAjax)
        {
            context.Result = new JsonResult(new { error = message }) { StatusCode = status };
        }
        else
        {
            context.Result = new ViewResult
            {
                ViewName = "~/Views/Shared/" + view + ".cshtml",
                StatusCode = status,
                ViewData = new ViewDataDictionary(metadata, context.ModelState)
                {
                    ["Message"] = message,
                    ["Target"] = target
                }
            };
        }
        context.ExceptionHandled = true;
    }
}
