import 'dart:convert';
import 'dart:developer';
// import 'package:flutter/foundation.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';

class ImageUploaderService {
  static final ImagePicker _picker = ImagePicker();

  // دالة لاختيار صورة من معرض الصور
  static Future<XFile?> pickImage() async {
    try {
      return await _picker.pickImage(source: ImageSource.gallery, imageQuality: 80);
    } catch (e) {
      // استخدام log بدلاً من print لرؤية الأخطاء في وضع الـ release
      log("Error picking image: $e");
      return null;
    }
  }

  // دالة لرفع الصورة إلى ImgBB وإرجاع الرابط
  static Future<String?> uploadImage(XFile image) async {
    // جلب مفتاح API من ملف .env
    final apiKey = dotenv.env['IMGBB_API_KEY'];
    if (apiKey == null || apiKey.isEmpty) {
      log("API Key for ImgBB not found in .env file");
      throw Exception("API Key for ImgBB not found");
    }

    final uri = Uri.parse('https://api.imgbb.com/1/upload?key=$apiKey');

    try {
      var request = http.MultipartRequest('POST', uri);

      // تحويل الصورة إلى bytes
      final bytes = await image.readAsBytes();
      final multipartFile = http.MultipartFile.fromBytes(
        'image',
        bytes,
        filename: image.name,
      );

      request.files.add(multipartFile);

      final response = await request.send();

      final responseBody = await response.stream.bytesToString();
      
      if (response.statusCode == 200) {
        final decodedBody = json.decode(responseBody);
        if (decodedBody['success'] == true && decodedBody['data'] != null) {
          // إرجاع رابط الصورة المباشر
          return decodedBody['data']['url'];
        } else {
           log('ImgBB API returned an error: ${decodedBody['error']['message']}');
           return null;
        }
      } else {
        log('Image upload failed with status: ${response.statusCode}');
        log('Response body: $responseBody');
        return null;
      }
    } catch (e) {
      log("Error uploading image: $e");
      return null;
    }
  }
}
