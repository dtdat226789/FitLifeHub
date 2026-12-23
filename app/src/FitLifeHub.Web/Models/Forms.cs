using System.ComponentModel.DataAnnotations;

namespace FitLifeHub.Web.Models;

/// <summary>Kiểm tra ngày nằm trong quá khứ (không tính hôm nay).</summary>
public sealed class PastDateAttribute : ValidationAttribute
{
    public PastDateAttribute() : base("{0} phải trước ngày hôm nay.") { }
    public override bool IsValid(object? value) => value is not DateTime d || d.Date < DateTime.Today;
}

public class HoiVienForm
{
    public string? MaHV { get; set; }

    [Display(Name = "Họ tên"), Required(ErrorMessage = "Vui lòng nhập {0}."), StringLength(100, ErrorMessage = "{0} tối đa {1} ký tự.")]
    public string HoTen { get; set; } = "";

    [Display(Name = "CCCD"), Required(ErrorMessage = "Vui lòng nhập {0}."), RegularExpression(@"^\d{12}$", ErrorMessage = "CCCD phải gồm đúng 12 chữ số.")]
    public string CCCD { get; set; } = "";

    [Display(Name = "Số điện thoại"), Required(ErrorMessage = "Vui lòng nhập {0}."), RegularExpression(@"^\d{10}$", ErrorMessage = "Số điện thoại phải gồm đúng 10 chữ số.")]
    public string SDT { get; set; } = "";

    [Display(Name = "Email"), EmailAddress(ErrorMessage = "Email không đúng định dạng."), StringLength(100)]
    public string? Email { get; set; }

    [Display(Name = "Giới tính"), Required(ErrorMessage = "Vui lòng chọn {0}."), RegularExpression("^(Nam|Nữ|Khác)$", ErrorMessage = "Giới tính không hợp lệ.")]
    public string GioiTinh { get; set; } = "Nam";

    [Display(Name = "Ngày sinh"), Required(ErrorMessage = "Vui lòng nhập {0}."), DataType(DataType.Date), PastDate]
    public DateTime? NgaySinh { get; set; }

    [Display(Name = "Trạng thái")]
    public string TrangThai { get; set; } = "Đang hoạt động";

    public static readonly string[] GioiTinhOptions = { "Nam", "Nữ", "Khác" };
    public static readonly string[] TrangThaiOptions = { "Đang hoạt động", "Tạm khóa", "Ngừng hoạt động" };
}

public class CheckInForm
{
    [Display(Name = "Mã hội viên"), Required(ErrorMessage = "Vui lòng nhập {0}."), StringLength(20)]
    public string MaHV { get; set; } = "";

    [Display(Name = "Thiết bị (cổng)"), Required(ErrorMessage = "Vui lòng chọn {0}.")]
    public string MaTB { get; set; } = "";

    /// <summary>Để trống = thời điểm hiện tại. Cho phép giả lập giờ cao điểm khi demo ngoài giờ.</summary>
    [Display(Name = "Giả lập thời điểm")]
    public DateTime? ThoiDiem { get; set; }
}

public class DatLichForm
{
    [Display(Name = "Mã hội viên"), Required(ErrorMessage = "Vui lòng nhập {0}.")]
    public string MaHV { get; set; } = "";

    [Display(Name = "Gói PT"), Required(ErrorMessage = "Vui lòng chọn {0}.")]
    public string MaDK { get; set; } = "";

    [Display(Name = "Chi nhánh"), Required(ErrorMessage = "Vui lòng chọn {0}.")]
    public string MaCN { get; set; } = "";

    [Display(Name = "Ngày tập"), Required(ErrorMessage = "Vui lòng chọn {0}."), DataType(DataType.Date)]
    public DateTime? Ngay { get; set; }

    [Display(Name = "HLV"), Required(ErrorMessage = "Vui lòng chọn {0}.")]
    public string MaNV { get; set; } = "";

    [Display(Name = "Giờ bắt đầu"), Required(ErrorMessage = "Vui lòng chọn {0}."), Range(5, 21, ErrorMessage = "Giờ bắt đầu từ 5 đến 21.")]
    public int? Gio { get; set; }

    [Display(Name = "Thời lượng (phút)"), Range(30, 180, ErrorMessage = "Thời lượng từ 30 đến 180 phút.")]
    public int SoPhut { get; set; } = 60;
}

public class HoaDonForm
{
    [Display(Name = "Chi nhánh"), Required(ErrorMessage = "Vui lòng chọn {0}.")]
    public string MaCN { get; set; } = "";

    [Display(Name = "Nhân viên lập"), Required(ErrorMessage = "Vui lòng chọn {0}.")]
    public string MaNV { get; set; } = "";

    [Display(Name = "Mã hội viên (bỏ trống nếu khách vãng lai)"), StringLength(20)]
    public string? MaHV { get; set; }

    [Display(Name = "Giảm giá (VNĐ)"), Range(0, 1_000_000_000, ErrorMessage = "{0} không hợp lệ.")]
    public decimal GiamGia { get; set; }

    /// <summary>Các gói được chọn (mỗi gói là một dòng, số lượng 1).</summary>
    public List<string> GoiChon { get; set; } = new();

    /// <summary>Số lượng từng sản phẩm (MaSP → số lượng, 0 = không mua).</summary>
    public Dictionary<string, int> SanPham { get; set; } = new();
}

public class ThanhToanForm
{
    [Required] public string MaHD { get; set; } = "";

    [Display(Name = "Hình thức"), Required(ErrorMessage = "Vui lòng chọn {0}."), RegularExpression("^(Tiền mặt|VNPay|Thẻ)$", ErrorMessage = "Hình thức không hợp lệ.")]
    public string HinhThuc { get; set; } = "Tiền mặt";

    [Display(Name = "Mã giao dịch"), StringLength(100)]
    public string? MaGiaoDich { get; set; }

    public static readonly string[] HinhThucOptions = { "Tiền mặt", "VNPay", "Thẻ" };
}

public class DieuChuyenForm
{
    [Display(Name = "Nhân viên"), Required(ErrorMessage = "Vui lòng chọn {0}.")]
    public string MaNV { get; set; } = "";

    [Display(Name = "Chi nhánh mới"), Required(ErrorMessage = "Vui lòng chọn {0}.")]
    public string MaCNMoi { get; set; } = "";

    [Display(Name = "Ngày hiệu lực"), Required(ErrorMessage = "Vui lòng chọn {0}."), DataType(DataType.Date)]
    public DateTime? NgayHieuLuc { get; set; }
}
