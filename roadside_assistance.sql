-- phpMyAdmin SQL Dump
-- version 5.2.1
-- https://www.phpmyadmin.net/
--
-- Host: 127.0.0.1
-- Generation Time: Mar 26, 2026 at 07:25 AM
-- Server version: 10.4.32-MariaDB
-- PHP Version: 8.2.12

SET SQL_MODE = "NO_AUTO_VALUE_ON_ZERO";
START TRANSACTION;
SET time_zone = "+00:00";


/*!40101 SET @OLD_CHARACTER_SET_CLIENT=@@CHARACTER_SET_CLIENT */;
/*!40101 SET @OLD_CHARACTER_SET_RESULTS=@@CHARACTER_SET_RESULTS */;
/*!40101 SET @OLD_COLLATION_CONNECTION=@@COLLATION_CONNECTION */;
/*!40101 SET NAMES utf8mb4 */;

--
-- Database: `roadside_assistance`
--

DELIMITER $$
--
-- Procedures
--
CREATE DEFINER=`root`@`localhost` PROCEDURE `sp_create_help_request` (IN `p_user_id` INT, IN `p_issue_type` VARCHAR(50), IN `p_description` TEXT, IN `p_lat` DECIMAL(10,8), IN `p_lng` DECIMAL(11,8), IN `p_address` TEXT, IN `p_vehicle_type` VARCHAR(20), IN `p_vehicle_make` VARCHAR(50), IN `p_vehicle_model` VARCHAR(50), IN `p_license_plate` VARCHAR(20))   BEGIN
    DECLARE v_request_code VARCHAR(50);
    
    -- Generate request code
    SET v_request_code = CONCAT('RA-', DATE_FORMAT(NOW(), '%Y%m%d'), '-', LPAD(FLOOR(RAND() * 10000), 4, '0'));
    
    -- Insert help request
    INSERT INTO help_requests (
        request_code, user_id, issue_type, description,
        request_lat, request_lng, address, vehicle_type,
        vehicle_make, vehicle_model, license_plate
    ) VALUES (
        v_request_code, p_user_id, p_issue_type, p_description,
        p_lat, p_lng, p_address, p_vehicle_type,
        p_vehicle_make, p_vehicle_model, p_license_plate
    );
    
    -- Return the request code
    SELECT v_request_code as request_code, LAST_INSERT_ID() as request_id;
END$$

CREATE DEFINER=`root`@`localhost` PROCEDURE `sp_find_nearby_providers` (IN `p_lat` DECIMAL(10,8), IN `p_lng` DECIMAL(11,8), IN `p_radius_km` INT, IN `p_service_type` VARCHAR(50))   BEGIN
    SELECT 
        sp.provider_id,
        sp.business_name,
        sp.service_types,
        sp.description,
        sp.rating,
        sp.completed_requests,
        sp.avg_response_time,
        u.name as provider_name,
        u.phone as contact_phone,
        u.email as contact_email,
        (6371 * acos(
            cos(radians(p_lat)) * 
            cos(radians(sp.service_lat)) * 
            cos(radians(sp.service_lng) - radians(p_lng)) + 
            sin(radians(p_lat)) * 
            sin(radians(sp.service_lat))
        )) as distance_km
    FROM service_providers sp
    JOIN users u ON sp.user_id = u.user_id
    WHERE sp.is_active = TRUE
        AND sp.is_verified = TRUE
        AND sp.availability = 'available'
        AND (p_service_type IS NULL OR sp.service_types LIKE CONCAT('%', p_service_type, '%'))
    HAVING distance_km <= IFNULL(p_radius_km, sp.service_radius)
    ORDER BY distance_km ASC
    LIMIT 10;
END$$

CREATE DEFINER=`root`@`localhost` PROCEDURE `sp_get_user_stats` (IN `p_user_id` INT)   BEGIN
    DECLARE v_total_requests INT;
    DECLARE v_completed_requests INT;
    DECLARE v_avg_rating DECIMAL(3,2);
    
    -- Get total requests
    SELECT COUNT(*) INTO v_total_requests
    FROM help_requests
    WHERE user_id = p_user_id;
    
    -- Get completed requests
    SELECT COUNT(*) INTO v_completed_requests
    FROM help_requests
    WHERE user_id = p_user_id AND status = 'completed';
    
    -- Get average rating (as provider)
    SELECT AVG(r.rating) INTO v_avg_rating
    FROM reviews r
    JOIN service_providers sp ON r.reviewee_id = sp.user_id
    WHERE sp.user_id = p_user_id AND r.type = 'user_to_provider';
    
    SELECT 
        v_total_requests as total_requests,
        v_completed_requests as completed_requests,
        COALESCE(v_avg_rating, 0.00) as avg_rating;
END$$

CREATE DEFINER=`root`@`localhost` PROCEDURE `sp_register_provider` (IN `p_user_id` INT, IN `p_business_name` VARCHAR(200), IN `p_business_phone` VARCHAR(20), IN `p_service_types` TEXT, IN `p_address` TEXT, IN `p_lat` DECIMAL(10,8), IN `p_lng` DECIMAL(11,8), IN `p_service_radius` INT, IN `p_experience` VARCHAR(10))   BEGIN
    DECLARE existing_count INT;
    
    -- Check if provider already exists for this user
    SELECT COUNT(*) INTO existing_count 
    FROM service_providers 
    WHERE user_id = p_user_id;
    
    IF existing_count > 0 THEN
        SIGNAL SQLSTATE '45000' 
        SET MESSAGE_TEXT = 'User is already registered as a service provider';
    END IF;
    
    -- Insert service provider
    INSERT INTO service_providers (
        user_id, business_name, business_phone, service_types,
        address, service_lat, service_lng, service_radius, experience
    ) VALUES (
        p_user_id, p_business_name, p_business_phone, p_service_types,
        p_address, p_lat, p_lng, p_service_radius, p_experience
    );
    
    -- Update user role to provider
    UPDATE users 
    SET role = 'provider', updated_at = NOW() 
    WHERE user_id = p_user_id;
    
    SELECT 'Provider registered successfully' as message, LAST_INSERT_ID() as provider_id;
END$$

CREATE DEFINER=`root`@`localhost` PROCEDURE `sp_update_provider_location` (IN `p_provider_id` INT, IN `p_lat` DECIMAL(10,8), IN `p_lng` DECIMAL(11,8), IN `p_availability` VARCHAR(20))   BEGIN
    UPDATE service_providers
    SET 
        current_lat = p_lat,
        current_lng = p_lng,
        availability = p_availability,
        updated_at = NOW()
    WHERE provider_id = p_provider_id;
    
    SELECT 'Location updated successfully' as message;
END$$

DELIMITER ;

-- --------------------------------------------------------

--
-- Table structure for table `chat_messages`
--

CREATE TABLE `chat_messages` (
  `id` int(11) NOT NULL,
  `request_id` int(11) NOT NULL,
  `sender_id` int(11) NOT NULL,
  `receiver_id` int(11) NOT NULL,
  `message` text NOT NULL,
  `message_type` enum('text','image','location','document') DEFAULT 'text',
  `file_url` varchar(255) DEFAULT NULL,
  `is_read` tinyint(1) DEFAULT 0,
  `read_at` datetime DEFAULT NULL,
  `created_at` timestamp NOT NULL DEFAULT current_timestamp()
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_general_ci;

-- --------------------------------------------------------

--
-- Table structure for table `help_requests`
--

CREATE TABLE `help_requests` (
  `id` int(11) NOT NULL,
  `request_id` varchar(50) NOT NULL,
  `user_id` int(11) NOT NULL,
  `issue_type` enum('breakdown','fuel','tire','battery','towing','lockout','other') NOT NULL,
  `description` text DEFAULT NULL,
  `latitude` decimal(10,8) NOT NULL,
  `longitude` decimal(11,8) NOT NULL,
  `address` text NOT NULL,
  `vehicle_type` enum('car','motorcycle','suv','truck','van') NOT NULL,
  `vehicle_make` varchar(50) DEFAULT NULL,
  `vehicle_model` varchar(50) DEFAULT NULL,
  `license_plate` varchar(20) DEFAULT NULL,
  `status` enum('pending','searching','accepted','en_route','arrived','in_progress','completed','cancelled','rejected') DEFAULT 'pending',
  `assigned_provider_id` int(11) DEFAULT NULL,
  `estimated_arrival` datetime DEFAULT NULL,
  `estimated_cost` decimal(10,2) DEFAULT NULL,
  `actual_cost` decimal(10,2) DEFAULT NULL,
  `user_rating` int(11) DEFAULT NULL,
  `provider_rating` int(11) DEFAULT NULL,
  `user_feedback` text DEFAULT NULL,
  `provider_feedback` text DEFAULT NULL,
  `distance` decimal(8,2) DEFAULT NULL COMMENT 'distance to provider in km',
  `duration` int(11) DEFAULT NULL COMMENT 'service duration in minutes',
  `completed_at` datetime DEFAULT NULL,
  `cancelled_at` datetime DEFAULT NULL,
  `cancelled_by` enum('user','provider','system') DEFAULT NULL,
  `cancellation_reason` text DEFAULT NULL,
  `payment_status` enum('pending','paid','failed','refunded') DEFAULT 'pending',
  `payment_method` enum('cash','card','wallet','upi','netbanking') DEFAULT NULL,
  `transaction_id` varchar(100) DEFAULT NULL,
  `notes` text DEFAULT NULL,
  `created_at` timestamp NOT NULL DEFAULT current_timestamp(),
  `updated_at` timestamp NOT NULL DEFAULT current_timestamp() ON UPDATE current_timestamp()
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_general_ci;

--
-- Dumping data for table `help_requests`
--

INSERT INTO `help_requests` (`id`, `request_id`, `user_id`, `issue_type`, `description`, `latitude`, `longitude`, `address`, `vehicle_type`, `vehicle_make`, `vehicle_model`, `license_plate`, `status`, `assigned_provider_id`, `estimated_arrival`, `estimated_cost`, `actual_cost`, `user_rating`, `provider_rating`, `user_feedback`, `provider_feedback`, `distance`, `duration`, `completed_at`, `cancelled_at`, `cancelled_by`, `cancellation_reason`, `payment_status`, `payment_method`, `transaction_id`, `notes`, `created_at`, `updated_at`) VALUES
(1, 'RA-20231201-0001', 1, 'tire', 'Flat tire on rear right wheel', 40.71280000, -74.00600000, '123 Main St, New York, NY', 'car', 'Toyota', 'Camry', 'ABC123', 'completed', 1, '2026-01-22 15:35:25', 80.00, 75.00, 5, NULL, NULL, NULL, NULL, NULL, '2026-01-22 14:20:25', NULL, NULL, NULL, 'pending', NULL, NULL, NULL, '2026-01-22 09:50:25', '2026-01-22 09:50:25'),
(2, 'RA-20231201-0002', 2, 'fuel', 'Out of gas on highway', 34.05220000, -118.24370000, '456 Sunset Blvd, Los Angeles, CA', 'suv', 'Honda', 'CR-V', 'XYZ789', 'completed', 2, '2026-01-22 15:30:25', 50.00, 45.00, 4, NULL, NULL, NULL, NULL, NULL, '2026-01-22 13:20:25', NULL, NULL, NULL, 'pending', NULL, NULL, NULL, '2026-01-22 09:50:25', '2026-01-22 09:50:25'),
(3, 'RA-20231201-0003', 1, 'battery', 'Car battery dead, need jumpstart', 40.71280000, -74.00600000, '123 Main St, New York, NY', 'car', 'Toyota', 'Camry', 'ABC123', 'pending', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'pending', NULL, NULL, NULL, '2026-01-22 09:50:25', '2026-01-22 09:50:25');

--
-- Triggers `help_requests`
--
DELIMITER $$
CREATE TRIGGER `tr_generate_request_id` BEFORE INSERT ON `help_requests` FOR EACH ROW BEGIN
    IF NEW.request_id IS NULL OR NEW.request_id = '' THEN
        SET NEW.request_id = CONCAT(
            'RA-',
            DATE_FORMAT(NOW(), '%Y%m%d'),
            '-',
            LPAD(FLOOR(RAND() * 10000), 4, '0')
        );
    END IF;
END
$$
DELIMITER ;
DELIMITER $$
CREATE TRIGGER `tr_update_completed_requests` AFTER UPDATE ON `help_requests` FOR EACH ROW BEGIN
    IF NEW.status = 'completed' AND OLD.status != 'completed' THEN
        UPDATE service_providers
        SET completed_requests = completed_requests + 1
        WHERE id = NEW.assigned_provider_id;
    END IF;
END
$$
DELIMITER ;

-- --------------------------------------------------------

--
-- Table structure for table `notifications`
--

CREATE TABLE `notifications` (
  `id` int(11) NOT NULL,
  `user_id` int(11) NOT NULL,
  `type` enum('new_request','request_accepted','provider_arrived','request_completed','payment_received','rating_received','promotion','system','reminder') NOT NULL,
  `title` varchar(200) NOT NULL,
  `message` text NOT NULL,
  `data` longtext CHARACTER SET utf8mb4 COLLATE utf8mb4_bin DEFAULT NULL CHECK (json_valid(`data`)),
  `priority` enum('low','medium','high') DEFAULT 'medium',
  `channel` enum('push','sms','email','in_app') DEFAULT 'in_app',
  `status` enum('sent','delivered','read','failed') DEFAULT 'sent',
  `is_read` tinyint(1) DEFAULT 0,
  `read_at` datetime DEFAULT NULL,
  `sent_at` timestamp NOT NULL DEFAULT current_timestamp(),
  `scheduled_for` datetime DEFAULT NULL,
  `retry_count` int(11) DEFAULT 0,
  `error_message` text DEFAULT NULL,
  `created_at` timestamp NOT NULL DEFAULT current_timestamp()
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_general_ci;

--
-- Dumping data for table `notifications`
--

INSERT INTO `notifications` (`id`, `user_id`, `type`, `title`, `message`, `data`, `priority`, `channel`, `status`, `is_read`, `read_at`, `sent_at`, `scheduled_for`, `retry_count`, `error_message`, `created_at`) VALUES
(1, 1, 'request_completed', 'Service Completed', 'Your roadside assistance request has been completed successfully', NULL, 'medium', 'in_app', 'sent', 1, NULL, '2026-01-22 09:50:25', NULL, 0, NULL, '2026-01-22 09:50:25'),
(2, 2, 'request_completed', 'Service Completed', 'Your fuel delivery request has been completed successfully', NULL, 'medium', 'in_app', 'sent', 1, NULL, '2026-01-22 09:50:25', NULL, 0, NULL, '2026-01-22 09:50:25'),
(3, 3, 'new_request', 'New Help Request', 'New tire service request nearby', NULL, 'medium', 'in_app', 'sent', 0, NULL, '2026-01-22 09:50:25', NULL, 0, NULL, '2026-01-22 09:50:25');

-- --------------------------------------------------------

--
-- Table structure for table `providers_notified`
--

CREATE TABLE `providers_notified` (
  `id` int(11) NOT NULL,
  `request_id` int(11) NOT NULL,
  `provider_id` int(11) NOT NULL,
  `notified_at` timestamp NOT NULL DEFAULT current_timestamp(),
  `responded_at` timestamp NULL DEFAULT NULL,
  `response` enum('accepted','rejected','no_response') DEFAULT 'no_response',
  `response_time` int(11) DEFAULT NULL COMMENT 'response time in seconds',
  `distance` decimal(8,2) DEFAULT NULL COMMENT 'distance to user in km'
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_general_ci;

-- --------------------------------------------------------

--
-- Table structure for table `reviews`
--

CREATE TABLE `reviews` (
  `id` int(11) NOT NULL,
  `request_id` int(11) NOT NULL,
  `reviewer_id` int(11) NOT NULL,
  `reviewee_id` int(11) NOT NULL,
  `type` enum('user_to_provider','provider_to_user') NOT NULL,
  `rating` int(11) NOT NULL,
  `comment` text DEFAULT NULL,
  `professionalism_rating` int(11) DEFAULT NULL,
  `punctuality_rating` int(11) DEFAULT NULL,
  `quality_rating` int(11) DEFAULT NULL,
  `communication_rating` int(11) DEFAULT NULL,
  `helpful_count` int(11) DEFAULT 0,
  `reply` text DEFAULT NULL,
  `replied_by` int(11) DEFAULT NULL,
  `replied_at` datetime DEFAULT NULL,
  `status` enum('active','reported','hidden') DEFAULT 'active',
  `created_at` timestamp NOT NULL DEFAULT current_timestamp(),
  `updated_at` timestamp NOT NULL DEFAULT current_timestamp() ON UPDATE current_timestamp()
) ;

--
-- Dumping data for table `reviews`
--

INSERT INTO `reviews` (`id`, `request_id`, `reviewer_id`, `reviewee_id`, `type`, `rating`, `comment`, `professionalism_rating`, `punctuality_rating`, `quality_rating`, `communication_rating`, `helpful_count`, `reply`, `replied_by`, `replied_at`, `status`, `created_at`, `updated_at`) VALUES
(1, 1, 1, 3, 'user_to_provider', 5, 'Excellent service, arrived quickly and fixed the tire professionally', NULL, NULL, NULL, NULL, 0, NULL, NULL, NULL, 'active', '2026-01-22 09:50:25', '2026-01-22 09:50:25'),
(2, 2, 2, 4, 'user_to_provider', 4, 'Good service, arrived on time with fuel', NULL, NULL, NULL, NULL, 0, NULL, NULL, NULL, 'active', '2026-01-22 09:50:25', '2026-01-22 09:50:25');

--
-- Triggers `reviews`
--
DELIMITER $$
CREATE TRIGGER `tr_update_provider_rating` AFTER INSERT ON `reviews` FOR EACH ROW BEGIN
    IF NEW.type = 'user_to_provider' THEN
        UPDATE service_providers sp
        JOIN users u ON u.id = NEW.reviewee_id
        SET sp.rating = (
            (sp.rating * sp.total_ratings + NEW.rating) / (sp.total_ratings + 1)
        ),
        sp.total_ratings = sp.total_ratings + 1
        WHERE sp.user_id = u.id;
    END IF;
END
$$
DELIMITER ;

-- --------------------------------------------------------

--
-- Table structure for table `service_providers`
--

CREATE TABLE `service_providers` (
  `id` int(11) NOT NULL,
  `user_id` int(11) NOT NULL,
  `business_name` varchar(200) NOT NULL,
  `business_phone` varchar(20) DEFAULT NULL,
  `business_email` varchar(100) DEFAULT NULL,
  `service_types` text NOT NULL,
  `description` text DEFAULT NULL,
  `address` text NOT NULL,
  `latitude` decimal(10,8) NOT NULL,
  `longitude` decimal(11,8) NOT NULL,
  `service_radius` int(11) DEFAULT 20 COMMENT 'in kilometers',
  `experience` enum('1-3','3-5','5-10','10+') DEFAULT NULL,
  `qualifications` text DEFAULT NULL,
  `certifications` text DEFAULT NULL,
  `availability` enum('available','busy','offline') DEFAULT 'offline',
  `working_hours_start` time DEFAULT NULL,
  `working_hours_end` time DEFAULT NULL,
  `working_days` text DEFAULT NULL,
  `rating` decimal(3,2) DEFAULT 0.00,
  `total_ratings` int(11) DEFAULT 0,
  `completed_requests` int(11) DEFAULT 0,
  `response_time` int(11) DEFAULT NULL COMMENT 'average response time in minutes',
  `base_fee` decimal(10,2) DEFAULT 0.00,
  `per_km_rate` decimal(10,2) DEFAULT 0.00,
  `service_fee` decimal(10,2) DEFAULT 0.00,
  `is_verified` tinyint(1) DEFAULT 0,
  `verification_status` enum('pending','verified','rejected') DEFAULT 'pending',
  `verification_notes` text DEFAULT NULL,
  `documents` longtext CHARACTER SET utf8mb4 COLLATE utf8mb4_bin DEFAULT NULL CHECK (json_valid(`documents`)),
  `current_latitude` decimal(10,8) DEFAULT NULL,
  `current_longitude` decimal(11,8) DEFAULT NULL,
  `is_active` tinyint(1) DEFAULT 1,
  `created_at` timestamp NOT NULL DEFAULT current_timestamp(),
  `updated_at` timestamp NOT NULL DEFAULT current_timestamp() ON UPDATE current_timestamp()
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_general_ci;

--
-- Dumping data for table `service_providers`
--

INSERT INTO `service_providers` (`id`, `user_id`, `business_name`, `business_phone`, `business_email`, `service_types`, `description`, `address`, `latitude`, `longitude`, `service_radius`, `experience`, `qualifications`, `certifications`, `availability`, `working_hours_start`, `working_hours_end`, `working_days`, `rating`, `total_ratings`, `completed_requests`, `response_time`, `base_fee`, `per_km_rate`, `service_fee`, `is_verified`, `verification_status`, `verification_notes`, `documents`, `current_latitude`, `current_longitude`, `is_active`, `created_at`, `updated_at`) VALUES
(1, 3, 'QuickFix Mechanics', '+1234567895', NULL, 'mechanic,battery,tire', '24/7 emergency roadside assistance with quick response times', '789 Service Rd, New York, NY', 40.71280000, -74.00600000, 50, '10+', NULL, NULL, 'available', NULL, NULL, NULL, 4.50, 120, 150, NULL, 0.00, 0.00, 0.00, 1, 'pending', NULL, NULL, NULL, NULL, 1, '2026-01-22 09:50:25', '2026-01-22 09:50:25'),
(2, 4, '24/7 Fuel Delivery', '+1234567896', NULL, 'fuel', 'Gas and diesel delivery within 15 minutes', '101 Fuel St, Los Angeles, CA', 34.05220000, -118.24370000, 30, '5-10', NULL, NULL, 'available', NULL, NULL, NULL, 4.20, 85, 200, NULL, 0.00, 0.00, 0.00, 1, 'pending', NULL, NULL, NULL, NULL, 1, '2026-01-22 09:50:25', '2026-01-22 09:50:25');

-- --------------------------------------------------------

--
-- Table structure for table `settings`
--

CREATE TABLE `settings` (
  `id` int(11) NOT NULL,
  `setting_key` varchar(100) NOT NULL,
  `setting_value` text DEFAULT NULL,
  `setting_type` enum('string','number','boolean','json','array') DEFAULT 'string',
  `description` text DEFAULT NULL,
  `created_at` timestamp NOT NULL DEFAULT current_timestamp(),
  `updated_at` timestamp NOT NULL DEFAULT current_timestamp() ON UPDATE current_timestamp()
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_general_ci;

--
-- Dumping data for table `settings`
--

INSERT INTO `settings` (`id`, `setting_key`, `setting_value`, `setting_type`, `description`, `created_at`, `updated_at`) VALUES
(1, 'platform_name', 'RoadAssist', 'string', 'Platform name', '2026-01-22 09:50:25', '2026-01-22 09:50:25'),
(2, 'platform_email', 'support@roadassist.com', 'string', 'Platform support email', '2026-01-22 09:50:25', '2026-01-22 09:50:25'),
(3, 'platform_phone', '1-800-ROAD-HELP', 'string', 'Platform helpline', '2026-01-22 09:50:25', '2026-01-22 09:50:25'),
(4, 'emergency_contact', '911', 'string', 'Emergency contact number', '2026-01-22 09:50:25', '2026-01-22 09:50:25'),
(5, 'default_currency', 'USD', 'string', 'Default currency', '2026-01-22 09:50:25', '2026-01-22 09:50:25'),
(6, 'platform_commission', '10', 'number', 'Platform commission percentage', '2026-01-22 09:50:25', '2026-01-22 09:50:25'),
(7, 'min_service_radius', '5', 'number', 'Minimum service radius in km', '2026-01-22 09:50:25', '2026-01-22 09:50:25'),
(8, 'max_service_radius', '100', 'number', 'Maximum service radius in km', '2026-01-22 09:50:25', '2026-01-22 09:50:25'),
(9, 'default_response_time', '15', 'number', 'Default estimated response time in minutes', '2026-01-22 09:50:25', '2026-01-22 09:50:25'),
(10, 'max_providers_notify', '10', 'number', 'Maximum providers to notify per request', '2026-01-22 09:50:25', '2026-01-22 09:50:25'),
(11, 'provider_timeout', '120', 'number', 'Provider response timeout in seconds', '2026-01-22 09:50:25', '2026-01-22 09:50:25'),
(12, 'enable_push_notifications', 'true', 'boolean', 'Enable push notifications', '2026-01-22 09:50:25', '2026-01-22 09:50:25'),
(13, 'enable_sms_notifications', 'false', 'boolean', 'Enable SMS notifications', '2026-01-22 09:50:25', '2026-01-22 09:50:25'),
(14, 'enable_email_notifications', 'true', 'boolean', 'Enable email notifications', '2026-01-22 09:50:25', '2026-01-22 09:50:25');

-- --------------------------------------------------------

--
-- Table structure for table `transactions`
--

CREATE TABLE `transactions` (
  `id` int(11) NOT NULL,
  `transaction_id` varchar(100) NOT NULL,
  `request_id` int(11) NOT NULL,
  `user_id` int(11) NOT NULL,
  `provider_id` int(11) DEFAULT NULL,
  `type` enum('payment','refund','withdrawal','topup','commission') NOT NULL,
  `amount` decimal(10,2) NOT NULL,
  `currency` varchar(3) DEFAULT 'USD',
  `fee` decimal(10,2) DEFAULT 0.00,
  `tax` decimal(10,2) DEFAULT 0.00,
  `net_amount` decimal(10,2) NOT NULL,
  `payment_method` enum('cash','card','wallet','upi','netbanking') DEFAULT NULL,
  `payment_gateway` varchar(50) DEFAULT NULL,
  `gateway_transaction_id` varchar(100) DEFAULT NULL,
  `gateway_response` longtext CHARACTER SET utf8mb4 COLLATE utf8mb4_bin DEFAULT NULL CHECK (json_valid(`gateway_response`)),
  `status` enum('pending','completed','failed','refunded') DEFAULT 'pending',
  `description` text DEFAULT NULL,
  `notes` text DEFAULT NULL,
  `ip_address` varchar(45) DEFAULT NULL,
  `user_agent` text DEFAULT NULL,
  `created_at` timestamp NOT NULL DEFAULT current_timestamp(),
  `updated_at` timestamp NOT NULL DEFAULT current_timestamp() ON UPDATE current_timestamp()
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_general_ci;

-- --------------------------------------------------------

--
-- Table structure for table `users`
--

CREATE TABLE `users` (
  `id` int(11) NOT NULL,
  `name` varchar(100) NOT NULL,
  `email` varchar(100) NOT NULL,
  `phone` varchar(20) NOT NULL,
  `password` varchar(255) NOT NULL,
  `role` enum('user','provider','admin') DEFAULT 'user',
  `profile_pic` varchar(255) DEFAULT NULL,
  `vehicle_type` enum('car','motorcycle','suv','truck','van') DEFAULT NULL,
  `vehicle_make` varchar(50) DEFAULT NULL,
  `vehicle_model` varchar(50) DEFAULT NULL,
  `license_plate` varchar(20) DEFAULT NULL,
  `latitude` decimal(10,8) DEFAULT NULL,
  `longitude` decimal(11,8) DEFAULT NULL,
  `address` text DEFAULT NULL,
  `is_active` tinyint(1) DEFAULT 1,
  `is_verified` tinyint(1) DEFAULT 0,
  `verification_token` varchar(100) DEFAULT NULL,
  `reset_token` varchar(100) DEFAULT NULL,
  `reset_token_expiry` datetime DEFAULT NULL,
  `fcm_token` text DEFAULT NULL,
  `socket_id` varchar(100) DEFAULT NULL,
  `last_login` datetime DEFAULT NULL,
  `created_at` timestamp NOT NULL DEFAULT current_timestamp(),
  `updated_at` timestamp NOT NULL DEFAULT current_timestamp() ON UPDATE current_timestamp()
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_general_ci;

--
-- Dumping data for table `users`
--

INSERT INTO `users` (`id`, `name`, `email`, `phone`, `password`, `role`, `profile_pic`, `vehicle_type`, `vehicle_make`, `vehicle_model`, `license_plate`, `latitude`, `longitude`, `address`, `is_active`, `is_verified`, `verification_token`, `reset_token`, `reset_token_expiry`, `fcm_token`, `socket_id`, `last_login`, `created_at`, `updated_at`) VALUES
(1, 'John Doe', 'john@example.com', '+1234567890', '$2y$10$92IXUNpkjO0rOQ5byMi.Ye4oKoEa3Ro9llC/.og/at2.uheWG/igi', 'user', NULL, 'car', 'Toyota', 'Camry', 'ABC123', 40.71280000, -74.00600000, '123 Main St, New York, NY', 1, 1, NULL, NULL, NULL, NULL, NULL, NULL, '2026-01-22 09:50:25', '2026-01-22 09:50:25'),
(2, 'Jane Smith', 'jane@example.com', '+1234567891', '$2y$10$92IXUNpkjO0rOQ5byMi.Ye4oKoEa3Ro9llC/.og/at2.uheWG/igi', 'user', NULL, 'suv', 'Honda', 'CR-V', 'XYZ789', 34.05220000, -118.24370000, '456 Sunset Blvd, Los Angeles, CA', 1, 1, NULL, NULL, NULL, NULL, NULL, NULL, '2026-01-22 09:50:25', '2026-01-22 09:50:25'),
(3, 'Mike Johnson', 'mike@example.com', '+1234567892', '$2y$10$92IXUNpkjO0rOQ5byMi.Ye4oKoEa3Ro9llC/.og/at2.uheWG/igi', 'provider', NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'New York, NY', 1, 1, NULL, NULL, NULL, NULL, NULL, NULL, '2026-01-22 09:50:25', '2026-01-22 09:50:25'),
(4, 'Sarah Wilson', 'sarah@example.com', '+1234567893', '$2y$10$92IXUNpkjO0rOQ5byMi.Ye4oKoEa3Ro9llC/.og/at2.uheWG/igi', 'provider', NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'Los Angeles, CA', 1, 1, NULL, NULL, NULL, NULL, NULL, NULL, '2026-01-22 09:50:25', '2026-01-22 09:50:25'),
(5, 'Admin User', 'admin@roadassist.com', '+1234567894', '$2y$10$92IXUNpkjO0rOQ5byMi.Ye4oKoEa3Ro9llC/.og/at2.uheWG/igi', 'admin', NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'Admin HQ', 1, 1, NULL, NULL, NULL, NULL, NULL, NULL, '2026-01-22 09:50:25', '2026-01-22 09:50:25'),
(6, 'Test User', 'test@example.com', '1234567890', '$2y$10$ayEkwFZXOjPdu.SGwJfTiuTxBVR5Az/cpJbUV9hAKFjHZgoPG/UCm', 'user', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 1, 0, NULL, NULL, NULL, NULL, NULL, NULL, '2026-01-22 11:45:27', '2026-01-22 11:45:27'),
(7, 'kiran kumar', 'kiran@gmail.com', '8125108052', '$2y$10$0kXU591K1RmPxXvX3T3WiOnsk.FqIBm6xVfcOqSUAH.LvPjPYHKB.', 'user', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 1, 0, NULL, NULL, NULL, NULL, NULL, NULL, '2026-03-26 05:50:22', '2026-03-26 05:50:22'),
(8, 'akunoori renuka', 'renu@gmail.com', '1234567890', '$2y$10$s6vMWvoSbf2T9SJgQp0dtegLomEB5zOnOpc67S3idxVLOfFs47fKa', 'user', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 1, 0, NULL, NULL, NULL, NULL, NULL, NULL, '2026-03-26 05:51:39', '2026-03-26 05:51:39'),
(9, 'akunoori renuka', 'renu02@gmail.com', '1234567890', '$2y$10$48lPkHE1bCVr7BtQ4V730uFK2ajxQtSMHqBIlx1kouC7po3ghGRVC', 'user', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 1, 0, NULL, NULL, NULL, NULL, NULL, NULL, '2026-03-26 05:53:15', '2026-03-26 05:53:15'),
(10, 'kundu priya', 'priya@gmail.com', '1234567890', '$2y$10$UFQf0GitZd2pKJHW0ij1FOwaODXmbAWr/JiZp4XoZ5oT6thxQE3Zi', 'user', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 1, 0, NULL, NULL, NULL, NULL, NULL, NULL, '2026-03-26 05:55:23', '2026-03-26 05:55:23');

-- --------------------------------------------------------

--
-- Stand-in structure for view `view_nearby_providers`
-- (See below for the actual view)
--
CREATE TABLE `view_nearby_providers` (
`id` int(11)
,`user_id` int(11)
,`business_name` varchar(200)
,`business_phone` varchar(20)
,`business_email` varchar(100)
,`service_types` text
,`description` text
,`address` text
,`latitude` decimal(10,8)
,`longitude` decimal(11,8)
,`service_radius` int(11)
,`experience` enum('1-3','3-5','5-10','10+')
,`qualifications` text
,`certifications` text
,`availability` enum('available','busy','offline')
,`working_hours_start` time
,`working_hours_end` time
,`working_days` text
,`rating` decimal(3,2)
,`total_ratings` int(11)
,`completed_requests` int(11)
,`response_time` int(11)
,`base_fee` decimal(10,2)
,`per_km_rate` decimal(10,2)
,`service_fee` decimal(10,2)
,`is_verified` tinyint(1)
,`verification_status` enum('pending','verified','rejected')
,`verification_notes` text
,`documents` longtext
,`current_latitude` decimal(10,8)
,`current_longitude` decimal(11,8)
,`is_active` tinyint(1)
,`created_at` timestamp
,`updated_at` timestamp
,`provider_name` varchar(100)
,`contact_phone` varchar(20)
,`contact_email` varchar(100)
,`distance_km` double
);

-- --------------------------------------------------------

--
-- Stand-in structure for view `view_provider_stats`
-- (See below for the actual view)
--
CREATE TABLE `view_provider_stats` (
`id` int(11)
,`user_id` int(11)
,`business_name` varchar(200)
,`business_phone` varchar(20)
,`business_email` varchar(100)
,`service_types` text
,`description` text
,`address` text
,`latitude` decimal(10,8)
,`longitude` decimal(11,8)
,`service_radius` int(11)
,`experience` enum('1-3','3-5','5-10','10+')
,`qualifications` text
,`certifications` text
,`availability` enum('available','busy','offline')
,`working_hours_start` time
,`working_hours_end` time
,`working_days` text
,`rating` decimal(3,2)
,`total_ratings` int(11)
,`completed_requests` int(11)
,`response_time` int(11)
,`base_fee` decimal(10,2)
,`per_km_rate` decimal(10,2)
,`service_fee` decimal(10,2)
,`is_verified` tinyint(1)
,`verification_status` enum('pending','verified','rejected')
,`verification_notes` text
,`documents` longtext
,`current_latitude` decimal(10,8)
,`current_longitude` decimal(11,8)
,`is_active` tinyint(1)
,`created_at` timestamp
,`updated_at` timestamp
,`provider_name` varchar(100)
,`total_requests` bigint(21)
,`avg_rating` decimal(14,4)
,`avg_response_time` decimal(24,4)
);

-- --------------------------------------------------------

--
-- Structure for view `view_nearby_providers`
--
DROP TABLE IF EXISTS `view_nearby_providers`;

CREATE ALGORITHM=UNDEFINED DEFINER=`root`@`localhost` SQL SECURITY DEFINER VIEW `view_nearby_providers`  AS SELECT `sp`.`id` AS `id`, `sp`.`user_id` AS `user_id`, `sp`.`business_name` AS `business_name`, `sp`.`business_phone` AS `business_phone`, `sp`.`business_email` AS `business_email`, `sp`.`service_types` AS `service_types`, `sp`.`description` AS `description`, `sp`.`address` AS `address`, `sp`.`latitude` AS `latitude`, `sp`.`longitude` AS `longitude`, `sp`.`service_radius` AS `service_radius`, `sp`.`experience` AS `experience`, `sp`.`qualifications` AS `qualifications`, `sp`.`certifications` AS `certifications`, `sp`.`availability` AS `availability`, `sp`.`working_hours_start` AS `working_hours_start`, `sp`.`working_hours_end` AS `working_hours_end`, `sp`.`working_days` AS `working_days`, `sp`.`rating` AS `rating`, `sp`.`total_ratings` AS `total_ratings`, `sp`.`completed_requests` AS `completed_requests`, `sp`.`response_time` AS `response_time`, `sp`.`base_fee` AS `base_fee`, `sp`.`per_km_rate` AS `per_km_rate`, `sp`.`service_fee` AS `service_fee`, `sp`.`is_verified` AS `is_verified`, `sp`.`verification_status` AS `verification_status`, `sp`.`verification_notes` AS `verification_notes`, `sp`.`documents` AS `documents`, `sp`.`current_latitude` AS `current_latitude`, `sp`.`current_longitude` AS `current_longitude`, `sp`.`is_active` AS `is_active`, `sp`.`created_at` AS `created_at`, `sp`.`updated_at` AS `updated_at`, `u`.`name` AS `provider_name`, `u`.`phone` AS `contact_phone`, `u`.`email` AS `contact_email`, 6371 * acos(cos(radians(40.7128)) * cos(radians(`sp`.`latitude`)) * cos(radians(`sp`.`longitude`) - radians(-74.0060)) + sin(radians(40.7128)) * sin(radians(`sp`.`latitude`))) AS `distance_km` FROM (`service_providers` `sp` join `users` `u` on(`sp`.`user_id` = `u`.`id`)) WHERE `sp`.`is_active` = 1 AND `sp`.`is_verified` = 1 AND `sp`.`availability` = 'available' ;

-- --------------------------------------------------------

--
-- Structure for view `view_provider_stats`
--
DROP TABLE IF EXISTS `view_provider_stats`;

CREATE ALGORITHM=UNDEFINED DEFINER=`root`@`localhost` SQL SECURITY DEFINER VIEW `view_provider_stats`  AS SELECT `sp`.`id` AS `id`, `sp`.`user_id` AS `user_id`, `sp`.`business_name` AS `business_name`, `sp`.`business_phone` AS `business_phone`, `sp`.`business_email` AS `business_email`, `sp`.`service_types` AS `service_types`, `sp`.`description` AS `description`, `sp`.`address` AS `address`, `sp`.`latitude` AS `latitude`, `sp`.`longitude` AS `longitude`, `sp`.`service_radius` AS `service_radius`, `sp`.`experience` AS `experience`, `sp`.`qualifications` AS `qualifications`, `sp`.`certifications` AS `certifications`, `sp`.`availability` AS `availability`, `sp`.`working_hours_start` AS `working_hours_start`, `sp`.`working_hours_end` AS `working_hours_end`, `sp`.`working_days` AS `working_days`, `sp`.`rating` AS `rating`, `sp`.`total_ratings` AS `total_ratings`, `sp`.`completed_requests` AS `completed_requests`, `sp`.`response_time` AS `response_time`, `sp`.`base_fee` AS `base_fee`, `sp`.`per_km_rate` AS `per_km_rate`, `sp`.`service_fee` AS `service_fee`, `sp`.`is_verified` AS `is_verified`, `sp`.`verification_status` AS `verification_status`, `sp`.`verification_notes` AS `verification_notes`, `sp`.`documents` AS `documents`, `sp`.`current_latitude` AS `current_latitude`, `sp`.`current_longitude` AS `current_longitude`, `sp`.`is_active` AS `is_active`, `sp`.`created_at` AS `created_at`, `sp`.`updated_at` AS `updated_at`, `u`.`name` AS `provider_name`, count(distinct `hr`.`id`) AS `total_requests`, avg(`hr`.`user_rating`) AS `avg_rating`, avg(timestampdiff(MINUTE,`hr`.`created_at`,`hr`.`completed_at`)) AS `avg_response_time` FROM ((`service_providers` `sp` join `users` `u` on(`sp`.`user_id` = `u`.`id`)) left join `help_requests` `hr` on(`sp`.`id` = `hr`.`assigned_provider_id`)) WHERE `hr`.`status` = 'completed' GROUP BY `sp`.`id` ;

--
-- Indexes for dumped tables
--

--
-- Indexes for table `chat_messages`
--
ALTER TABLE `chat_messages`
  ADD PRIMARY KEY (`id`),
  ADD KEY `idx_chat_request_id` (`request_id`),
  ADD KEY `idx_chat_sender_id` (`sender_id`),
  ADD KEY `idx_chat_receiver_id` (`receiver_id`),
  ADD KEY `idx_chat_read` (`is_read`);

--
-- Indexes for table `help_requests`
--
ALTER TABLE `help_requests`
  ADD PRIMARY KEY (`id`),
  ADD UNIQUE KEY `request_id` (`request_id`),
  ADD UNIQUE KEY `idx_hr_request_id` (`request_id`),
  ADD KEY `idx_hr_user_id` (`user_id`),
  ADD KEY `idx_hr_provider_id` (`assigned_provider_id`),
  ADD KEY `idx_hr_status` (`status`),
  ADD KEY `idx_hr_location` (`latitude`,`longitude`),
  ADD KEY `idx_hr_created` (`created_at`),
  ADD KEY `idx_hr_issue_type` (`issue_type`),
  ADD KEY `idx_hr_payment_status` (`payment_status`),
  ADD KEY `idx_help_requests_user` (`user_id`,`created_at`),
  ADD KEY `idx_help_requests_provider` (`assigned_provider_id`),
  ADD KEY `idx_help_requests_status` (`status`),
  ADD KEY `idx_help_requests_created` (`created_at`);

--
-- Indexes for table `notifications`
--
ALTER TABLE `notifications`
  ADD PRIMARY KEY (`id`),
  ADD KEY `idx_notifications_user_id` (`user_id`),
  ADD KEY `idx_notifications_type` (`type`),
  ADD KEY `idx_notifications_read` (`is_read`),
  ADD KEY `idx_notifications_created` (`created_at`),
  ADD KEY `idx_notifications_user` (`user_id`,`is_read`,`created_at`);

--
-- Indexes for table `providers_notified`
--
ALTER TABLE `providers_notified`
  ADD PRIMARY KEY (`id`),
  ADD UNIQUE KEY `idx_pn_unique` (`request_id`,`provider_id`),
  ADD KEY `idx_pn_request_id` (`request_id`),
  ADD KEY `idx_pn_provider_id` (`provider_id`);

--
-- Indexes for table `reviews`
--
ALTER TABLE `reviews`
  ADD PRIMARY KEY (`id`),
  ADD UNIQUE KEY `request_id` (`request_id`),
  ADD UNIQUE KEY `idx_reviews_request_id` (`request_id`),
  ADD UNIQUE KEY `idx_reviews_request` (`request_id`),
  ADD KEY `reviewer_id` (`reviewer_id`),
  ADD KEY `replied_by` (`replied_by`),
  ADD KEY `idx_reviews_reviewee_id` (`reviewee_id`),
  ADD KEY `idx_reviews_type` (`type`),
  ADD KEY `idx_reviews_rating` (`rating`),
  ADD KEY `idx_reviews_reviewee` (`reviewee_id`,`type`);

--
-- Indexes for table `service_providers`
--
ALTER TABLE `service_providers`
  ADD PRIMARY KEY (`id`),
  ADD UNIQUE KEY `user_id` (`user_id`),
  ADD KEY `idx_sp_user_id` (`user_id`),
  ADD KEY `idx_sp_location` (`latitude`,`longitude`),
  ADD KEY `idx_sp_availability` (`availability`),
  ADD KEY `idx_sp_verified` (`is_verified`),
  ADD KEY `idx_sp_active` (`is_active`),
  ADD KEY `idx_sp_rating` (`rating`);

--
-- Indexes for table `settings`
--
ALTER TABLE `settings`
  ADD PRIMARY KEY (`id`),
  ADD UNIQUE KEY `setting_key` (`setting_key`);

--
-- Indexes for table `transactions`
--
ALTER TABLE `transactions`
  ADD PRIMARY KEY (`id`),
  ADD UNIQUE KEY `transaction_id` (`transaction_id`),
  ADD UNIQUE KEY `idx_txn_transaction_id` (`transaction_id`),
  ADD KEY `request_id` (`request_id`),
  ADD KEY `idx_txn_user_id` (`user_id`),
  ADD KEY `idx_txn_provider_id` (`provider_id`),
  ADD KEY `idx_txn_status` (`status`),
  ADD KEY `idx_txn_created` (`created_at`),
  ADD KEY `idx_transactions_user` (`user_id`),
  ADD KEY `idx_transactions_provider` (`provider_id`),
  ADD KEY `idx_transactions_status` (`status`);

--
-- Indexes for table `users`
--
ALTER TABLE `users`
  ADD PRIMARY KEY (`id`),
  ADD UNIQUE KEY `email` (`email`),
  ADD KEY `idx_users_email` (`email`),
  ADD KEY `idx_users_phone` (`phone`),
  ADD KEY `idx_users_role` (`role`),
  ADD KEY `idx_users_active` (`is_active`),
  ADD KEY `idx_users_location` (`latitude`,`longitude`),
  ADD KEY `idx_users_created` (`created_at`);

--
-- AUTO_INCREMENT for dumped tables
--

--
-- AUTO_INCREMENT for table `chat_messages`
--
ALTER TABLE `chat_messages`
  MODIFY `id` int(11) NOT NULL AUTO_INCREMENT;

--
-- AUTO_INCREMENT for table `help_requests`
--
ALTER TABLE `help_requests`
  MODIFY `id` int(11) NOT NULL AUTO_INCREMENT, AUTO_INCREMENT=4;

--
-- AUTO_INCREMENT for table `notifications`
--
ALTER TABLE `notifications`
  MODIFY `id` int(11) NOT NULL AUTO_INCREMENT, AUTO_INCREMENT=4;

--
-- AUTO_INCREMENT for table `providers_notified`
--
ALTER TABLE `providers_notified`
  MODIFY `id` int(11) NOT NULL AUTO_INCREMENT;

--
-- AUTO_INCREMENT for table `reviews`
--
ALTER TABLE `reviews`
  MODIFY `id` int(11) NOT NULL AUTO_INCREMENT;

--
-- AUTO_INCREMENT for table `service_providers`
--
ALTER TABLE `service_providers`
  MODIFY `id` int(11) NOT NULL AUTO_INCREMENT, AUTO_INCREMENT=3;

--
-- AUTO_INCREMENT for table `settings`
--
ALTER TABLE `settings`
  MODIFY `id` int(11) NOT NULL AUTO_INCREMENT, AUTO_INCREMENT=16;

--
-- AUTO_INCREMENT for table `transactions`
--
ALTER TABLE `transactions`
  MODIFY `id` int(11) NOT NULL AUTO_INCREMENT;

--
-- AUTO_INCREMENT for table `users`
--
ALTER TABLE `users`
  MODIFY `id` int(11) NOT NULL AUTO_INCREMENT, AUTO_INCREMENT=11;

--
-- Constraints for dumped tables
--

--
-- Constraints for table `chat_messages`
--
ALTER TABLE `chat_messages`
  ADD CONSTRAINT `chat_messages_ibfk_1` FOREIGN KEY (`request_id`) REFERENCES `help_requests` (`id`) ON DELETE CASCADE,
  ADD CONSTRAINT `chat_messages_ibfk_2` FOREIGN KEY (`sender_id`) REFERENCES `users` (`id`) ON DELETE CASCADE,
  ADD CONSTRAINT `chat_messages_ibfk_3` FOREIGN KEY (`receiver_id`) REFERENCES `users` (`id`) ON DELETE CASCADE;

--
-- Constraints for table `help_requests`
--
ALTER TABLE `help_requests`
  ADD CONSTRAINT `help_requests_ibfk_1` FOREIGN KEY (`user_id`) REFERENCES `users` (`id`) ON DELETE CASCADE,
  ADD CONSTRAINT `help_requests_ibfk_2` FOREIGN KEY (`assigned_provider_id`) REFERENCES `service_providers` (`id`) ON DELETE SET NULL;

--
-- Constraints for table `notifications`
--
ALTER TABLE `notifications`
  ADD CONSTRAINT `notifications_ibfk_1` FOREIGN KEY (`user_id`) REFERENCES `users` (`id`) ON DELETE CASCADE;

--
-- Constraints for table `providers_notified`
--
ALTER TABLE `providers_notified`
  ADD CONSTRAINT `providers_notified_ibfk_1` FOREIGN KEY (`request_id`) REFERENCES `help_requests` (`id`) ON DELETE CASCADE,
  ADD CONSTRAINT `providers_notified_ibfk_2` FOREIGN KEY (`provider_id`) REFERENCES `service_providers` (`id`) ON DELETE CASCADE;

--
-- Constraints for table `reviews`
--
ALTER TABLE `reviews`
  ADD CONSTRAINT `reviews_ibfk_1` FOREIGN KEY (`request_id`) REFERENCES `help_requests` (`id`) ON DELETE CASCADE,
  ADD CONSTRAINT `reviews_ibfk_2` FOREIGN KEY (`reviewer_id`) REFERENCES `users` (`id`) ON DELETE CASCADE,
  ADD CONSTRAINT `reviews_ibfk_3` FOREIGN KEY (`reviewee_id`) REFERENCES `users` (`id`) ON DELETE CASCADE,
  ADD CONSTRAINT `reviews_ibfk_4` FOREIGN KEY (`replied_by`) REFERENCES `users` (`id`) ON DELETE SET NULL;

--
-- Constraints for table `service_providers`
--
ALTER TABLE `service_providers`
  ADD CONSTRAINT `service_providers_ibfk_1` FOREIGN KEY (`user_id`) REFERENCES `users` (`id`) ON DELETE CASCADE;

--
-- Constraints for table `transactions`
--
ALTER TABLE `transactions`
  ADD CONSTRAINT `transactions_ibfk_1` FOREIGN KEY (`request_id`) REFERENCES `help_requests` (`id`) ON DELETE CASCADE,
  ADD CONSTRAINT `transactions_ibfk_2` FOREIGN KEY (`user_id`) REFERENCES `users` (`id`) ON DELETE CASCADE,
  ADD CONSTRAINT `transactions_ibfk_3` FOREIGN KEY (`provider_id`) REFERENCES `service_providers` (`id`) ON DELETE SET NULL;
COMMIT;

/*!40101 SET CHARACTER_SET_CLIENT=@OLD_CHARACTER_SET_CLIENT */;
/*!40101 SET CHARACTER_SET_RESULTS=@OLD_CHARACTER_SET_RESULTS */;
/*!40101 SET COLLATION_CONNECTION=@OLD_COLLATION_CONNECTION */;
