using System.ComponentModel.DataAnnotations;
using FitLifeHub.Web.Data;
using FitLifeHub.Web.Models;

namespace FitLifeHub.Tests;

public class SqlErrorClassifierTests
{
    [Theory]
    [InlineData(50106, SqlErrorKind.Business)]
    [InlineData(50000, SqlErrorKind.Business)]
    [InlineData(18456, SqlErrorKind.Connection)]
    [InlineData(4060, SqlErrorKind.Connection)]
    [InlineData(-2, SqlErrorKind.Connection)]
    [InlineData(53, SqlErrorKind.Connection)]
    [InlineData(2627, SqlErrorKind.Constraint)]
    [InlineData(547, SqlErrorKind.Constraint)]
    [InlineData(1205, SqlErrorKind.Deadlock)]
    [InlineData(208, SqlErrorKind.Other)]
    public void Classify_maps_sql_error_numbers(int number, SqlErrorKind expected) =>
        Assert.Equal(expected, SqlErrorClassifier.Classify(number));

    [Fact]
    public void Open_failure_with_unknown_number_is_reported_as_connection_problem() =>
        Assert.Contains("Không kết nối được SQL Server", SqlErrorClassifier.OpenFailureMessage(0));

    [Fact]
    public void Login_failure_has_specific_message() =>
        Assert.Contains("Đăng nhập", SqlErrorClassifier.FriendlyMessage(18456));
}

public class FormValidationTests
{
    private static List<ValidationResult> Validate(object model)
    {
        var results = new List<ValidationResult>();
        Validator.TryValidateObject(model, new ValidationContext(model), results, validateAllProperties: true);
        return results;
    }

    private static HoiVienForm ValidMember() => new()
    {
        HoTen = "Nguyễn Văn A", CCCD = "079200000001", SDT = "0901234567", Email = "a@fitlife.vn",
        GioiTinh = "Nam", NgaySinh = new DateTime(2000, 1, 1)
    };

    [Fact]
    public void Valid_member_passes() => Assert.Empty(Validate(ValidMember()));

    [Theory]
    [InlineData("12345")]
    [InlineData("07920000000A")]
    [InlineData("0792000000011")]
    public void Cccd_must_have_exactly_12_digits(string cccd)
    {
        var f = ValidMember(); f.CCCD = cccd;
        Assert.Contains(Validate(f), r => r.MemberNames.Contains(nameof(HoiVienForm.CCCD)));
    }

    [Theory]
    [InlineData("090123456")]
    [InlineData("09012345678")]
    [InlineData("09012a4567")]
    public void Phone_must_have_exactly_10_digits(string sdt)
    {
        var f = ValidMember(); f.SDT = sdt;
        Assert.Contains(Validate(f), r => r.MemberNames.Contains(nameof(HoiVienForm.SDT)));
    }

    [Fact]
    public void Birthday_cannot_be_today_or_future()
    {
        var f = ValidMember(); f.NgaySinh = DateTime.Today;
        Assert.Contains(Validate(f), r => r.MemberNames.Contains(nameof(HoiVienForm.NgaySinh)));
    }

    [Fact]
    public void Invalid_email_and_gender_are_rejected()
    {
        var f = ValidMember(); f.Email = "khong-hop-le"; f.GioiTinh = "X";
        var r = Validate(f);
        Assert.Contains(r, x => x.MemberNames.Contains(nameof(HoiVienForm.Email)));
        Assert.Contains(r, x => x.MemberNames.Contains(nameof(HoiVienForm.GioiTinh)));
    }

    [Fact]
    public void Booking_hour_and_duration_ranges()
    {
        var f = new DatLichForm { MaHV = "HV1", MaDK = "DK1", MaCN = "CN01", MaNV = "NV1", Ngay = DateTime.Today, Gio = 23, SoPhut = 10 };
        var r = Validate(f);
        Assert.Contains(r, x => x.MemberNames.Contains(nameof(DatLichForm.Gio)));
        Assert.Contains(r, x => x.MemberNames.Contains(nameof(DatLichForm.SoPhut)));
    }
}
