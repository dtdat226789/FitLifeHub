using FitLifeHub.Web.Data;
using Microsoft.AspNetCore.Mvc;

namespace FitLifeHub.Web.Controllers;

/// <summary>Lớp cha: tiện ích hiển thị thông báo và chuyển lỗi nghiệp vụ thành lỗi form.</summary>
public abstract class AppController : Controller
{
    protected void Success(string message) => TempData["Success"] = message;
    protected void Error(string message) => TempData["Error"] = message;

    /// <summary>Chạy thao tác ghi; lỗi nghiệp vụ từ stored procedure được đưa vào ModelState để hiện trên form.</summary>
    protected async Task<bool> TryRunAsync(Func<Task> action, string? field = null)
    {
        try
        {
            await action();
            return true;
        }
        catch (BusinessRuleException ex)
        {
            ModelState.AddModelError(field ?? string.Empty, ex.Message);
            return false;
        }
    }
}
